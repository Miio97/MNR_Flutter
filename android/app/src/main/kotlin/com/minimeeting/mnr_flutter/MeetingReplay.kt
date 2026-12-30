package com.minimeeting.mnr_flutter

import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTrack
import android.media.MediaCodec
import android.media.MediaFormat
import android.media.PlaybackParams
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.ArrayDeque

/** Codec calls and AudioTrack writes run exclusively on the assistant worker. */
internal class OpusPipe(private val encode: Boolean) : AutoCloseable {
    private val codec =
        if (encode) MediaCodec.createEncoderByType("audio/opus")
        else MediaCodec.createDecoderByType("audio/opus")
    private val info = MediaCodec.BufferInfo()
    private val sent = ArrayDeque<Pair<Long, Boolean>>()

    init {
        try {
            val fmt = MediaFormat.createAudioFormat("audio/opus", 48000, 1)
            fmt.setInteger(MediaFormat.KEY_MAX_INPUT_SIZE, 4096)
            if (encode) {
                fmt.setInteger(MediaFormat.KEY_BIT_RATE, 32000)
            } else {
                val head = ByteBuffer.allocate(19).order(ByteOrder.LITTLE_ENDIAN)
                head
                    .put("OpusHead".toByteArray())
                    .put(1)
                    .put(1)
                    .putShort(0)
                    .putInt(48000)
                    .putShort(0)
                    .put(0)
                head.flip()
                fmt.setByteBuffer("csd-0", head)
                fmt.setByteBuffer("csd-1", ByteBuffer.allocate(8))
                fmt.setByteBuffer("csd-2", ByteBuffer.allocate(8))
            }
            codec.configure(fmt, null, null, if (encode) MediaCodec.CONFIGURE_FLAG_ENCODE else 0)
            codec.start()
        } catch (e: Exception) {
            codec.release()
            throw e
        }
    }

    fun submit(time: Long, quiet: Boolean, write: (ByteBuffer) -> Unit): Boolean {
        val i = codec.dequeueInputBuffer(0)
        if (i < 0) return false
        val buf = checkNotNull(codec.getInputBuffer(i)).order(ByteOrder.nativeOrder())
        buf.clear()
        write(buf)
        codec.queueInputBuffer(i, 0, buf.position(), time * 1000, 0)
        sent.add(time to quiet)
        check(sent.size <= 12)
        return true
    }

    fun drain(read: (Long, Boolean, ByteBuffer) -> Unit) {
        while (true) {
            val i = codec.dequeueOutputBuffer(info, 0)
            if (i == MediaCodec.INFO_TRY_AGAIN_LATER) return
            if (i < 0) continue
            try {
                if (
                    info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG == 0 &&
                        info.size > 0 &&
                        sent.isNotEmpty()
                ) {
                    val (time, quiet) = sent.removeFirst()
                    val out = checkNotNull(codec.getOutputBuffer(i))
                    out.position(info.offset)
                    out.limit(info.offset + info.size)
                    read(time, quiet, out)
                }
            } finally {
                codec.releaseOutputBuffer(i, false)
            }
        }
    }

    val pending
        get() = sent.size

    override fun close() {
        codec.release()
        sent.clear()
    }
}

internal class MeetingReplay(private val mute: (Boolean) -> Unit) {
    val ring = CatchUpBuffer()
    private var writer: OpusPipe? = null
    private var reader: OpusPipe? = null
    private var speaker: AudioTrack? = null
    private val queued = ArrayDeque<ByteBuffer>()
    private var frames = 0L
    private var tailPadding = 0
    private var draining = false
    private val silenceBlock = ByteBuffer.allocateDirect(1920)
    private var next = 0L
    private var silence = 0
    private var lastProgress = 0L
    private val positions = ArrayDeque<Pair<Long, Long>>()
    var cursor = 0L
        private set

    var speed = 1.5f
        set(v) {
            field = v.coerceIn(1f, 3f)
            if (playing) applySpeed()
        }

    var volume = 1f
        set(v) {
            field = v.coerceIn(0f, 1f)
            speaker?.setVolume(field)
        }

    var skip = false
    var replay = false
        private set

    var playing = false
        private set

    fun encode(ms: Long, samples: ShortArray) {
        val codec = writer ?: OpusPipe(true).also { writer = it }
        codec.drain { time, quiet, buf ->
            val data = ByteArray(buf.remaining())
            buf.get(data)
            ring.append(CatchUpBuffer.Packet(time, data, quiet))
        }
        if (
            !codec.submit(ms, MeetingPcm.quiet(samples)) { buf ->
                buf.asShortBuffer().put(samples)
                buf.position(samples.size * 2)
            }
        )
            gap()
    }

    fun gap() {
        if (ring.count > 0) ring.mark(ring.end, "Gián đoạn")
    }

    fun finishInput() {
        writer?.close()
        writer = null
    }

    private fun applySpeed() {
        speaker?.playbackParams = PlaybackParams().allowDefaults().setPitch(1f).setSpeed(speed)
    }

    fun play(now: Long) {
        if (ring.count == 0) return
        if (!replay) cursor = ring.first
        resetOutput()
        next = cursor.coerceIn(ring.first, ring.end)
        reader = OpusPipe(false)
        val min =
            AudioTrack.getMinBufferSize(
                48000,
                AudioFormat.CHANNEL_OUT_MONO,
                AudioFormat.ENCODING_PCM_16BIT,
            )
        val audio =
            AudioTrack.Builder()
                .setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_VOICE_COMMUNICATION)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                        .build()
                )
                .setAudioFormat(
                    AudioFormat.Builder()
                        .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                        .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                        .setSampleRate(48000)
                        .build()
                )
                .setBufferSizeInBytes(maxOf(28800, min * 4))
                .setTransferMode(AudioTrack.MODE_STREAM)
                .build()
        speaker = audio
        check(audio.state == AudioTrack.STATE_INITIALIZED)
        // AudioTrack otherwise waits for a full device buffer, larger than our 200 ms window.
        if (android.os.Build.VERSION.SDK_INT >= 31) audio.setStartThresholdInFrames(1920)
        replay = true
        mute(true)
        lastProgress = now
        audio.setVolume(volume)
        applySpeed()
        audio.play()
        playing = true
    }

    fun pause() {
        resetOutput()
    }

    fun seek(offset: Long, now: Long) {
        if (ring.count == 0) return
        cursor = ring.first + offset.coerceIn(0, ring.duration)
        if (!replay) {
            replay = true
            mute(true)
        }
        if (playing) play(now)
    }

    fun tick(now: Long) {
        ring.trim(now)
        if (!replay) return
        if (ring.count == 0) {
            live()
            return
        }
        if (cursor < ring.first) {
            seek(0, now)
            return
        }
        val output = speaker ?: return
        val decoder = reader ?: return
        val head = output.playbackHeadPosition.toLong() and 0xffffffffL
        while (positions.isNotEmpty() && positions.first.first <= head) {
            cursor = positions.removeFirst().second
            lastProgress = now
        }
        check(now - lastProgress < 3000) {
            "Audio stalled head=$head frames=$frames pending=${decoder.pending} queued=${queued.size}"
        }
        decoder.drain { time, _, data ->
            val copy = ByteBuffer.allocateDirect(data.remaining())
            copy.put(data)
            copy.flip()
            queued.add(copy)
            frames += copy.remaining() / 2
            positions.add(frames to (time + 20))
        }
        while (queued.isNotEmpty()) {
            val buf = queued.first
            val n = output.write(buf, buf.remaining(), AudioTrack.WRITE_NON_BLOCKING)
            check(n >= 0)
            if (buf.hasRemaining()) break
            queued.removeFirst()
        }
        // Bound decoded audio in flight even at 3x. Preserve the original timeline.
        for (i in 0 until 12) {
            if (positions.size + decoder.pending >= maxOf(10, output.bufferSizeInFrames / 960 + 2))
                break
            val p = if (draining) null else ring.next(next)
            if (p == null) {
                // Finish just this tail even if the writer keeps appending live packets.
                draining = true
                if (decoder.pending == 0 && queued.isEmpty()) {
                    if (positions.isEmpty()) live()
                    else if (tailPadding < output.bufferSizeInFrames + 4800) {
                        // Flush time stretching lookahead even for a very short last packet.
                        silenceBlock.clear()
                        val written =
                            output.write(silenceBlock, 1920, AudioTrack.WRITE_NON_BLOCKING)
                        check(written >= 0)
                        tailPadding += written / 2
                        frames += written / 2
                    }
                }
                return
            }
            if (skip && p.quiet && ++silence > 15) {
                next = p.time + 20
                if (positions.isEmpty()) cursor = next
                lastProgress = now
                continue
            }
            if (!p.quiet) silence = 0
            if (!decoder.submit(p.time, p.quiet) { it.put(p.data) }) break
            next = p.time + 20
        }
    }

    private fun resetOutput() {
        playing = false
        speaker?.let { a ->
            runCatching {
                a.pause()
                a.flush()
            }
            a.release()
        }
        speaker = null
        reader?.close()
        reader = null
        frames = 0
        silence = 0
        tailPadding = 0
        draining = false
        queued.clear()
        positions.clear()
    }

    fun live() {
        resetOutput()
        if (replay) mute(false)
        replay = false
        cursor = 0
    }

    fun clear() {
        live()
        finishInput()
        ring.clear()
    }
}
