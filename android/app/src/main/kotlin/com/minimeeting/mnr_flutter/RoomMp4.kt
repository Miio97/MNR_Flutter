package com.minimeeting.mnr_flutter

import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaFormat
import android.media.MediaMuxer
import android.os.SystemClock
import android.view.Surface
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder

/** Synchronous codecs and muxer confined to one worker. All timestamps exclude pauses. */
internal class RoomMp4(
    private val output: File,
    private val video: RoomVideo,
    private val audio: RoomAudio,
) {
    private class Track {
        var encoder: MediaCodec? = null
        var index = -1
        var lastUs = -1L
        var ended = false
    }

    private data class Sample(val track: Track, val data: ByteBuffer, val info: MediaCodec.BufferInfo)
    private val avc = Track()
    private val aac = Track()
    private var muxer: MediaMuxer? = null
    private var surface: Surface? = null
    private var muxing = false
    private val pending = mutableListOf<Sample>()
    private var audioUs = 0L
    private var videoUs = -100_000L
    private var startNs = 0L
    private var pauseNs = 0L
    private var released = false
    private var nextStorageCheck = 0L

    fun open() {
        check(output.usableSpace > 16L * 1024 * 1024)
        muxer = MediaMuxer(output.path, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
        val videoFormat = MediaFormat.createVideoFormat(
            MediaFormat.MIMETYPE_VIDEO_AVC, RoomVideo.WIDTH, RoomVideo.HEIGHT
        ).apply {
            setInteger(MediaFormat.KEY_COLOR_FORMAT, MediaCodecInfo.CodecCapabilities.COLOR_FormatSurface)
            setInteger(MediaFormat.KEY_BIT_RATE, 2_500_000)
            setInteger(MediaFormat.KEY_FRAME_RATE, 15)
            setInteger(MediaFormat.KEY_I_FRAME_INTERVAL, 2)
        }
        val audioFormat = MediaFormat.createAudioFormat(MediaFormat.MIMETYPE_AUDIO_AAC, 48000, 1).apply {
            setInteger(MediaFormat.KEY_AAC_PROFILE, MediaCodecInfo.CodecProfileLevel.AACObjectLC)
            setInteger(MediaFormat.KEY_BIT_RATE, 96000)
            setInteger(MediaFormat.KEY_MAX_INPUT_SIZE, 4096)
        }
        val v = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_VIDEO_AVC)
        avc.encoder = v
        v.configure(videoFormat, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
        surface = v.createInputSurface()
        v.start()
        val a = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_AUDIO_AAC)
        aac.encoder = a
        a.configure(audioFormat, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
        a.start()
        video.open(checkNotNull(surface))
    }

    fun begin() {
        startNs = System.nanoTime()
        tick()
    }

    fun pause() {
        if (pauseNs == 0L) pauseNs = System.nanoTime()
    }

    fun resume() {
        if (pauseNs != 0L) startNs += System.nanoTime() - pauseNs
        pauseNs = 0L
    }

    /** False means low storage. Leave space for the MP4 index and thumbnail. */
    fun tick(): Boolean {
        if (pauseNs != 0L) return true
        val nowUs = (System.nanoTime() - startNs) / 1000
        drain(avc)
        drain(aac)
        // Drop stale sound after CPU starvation instead of growing an unbounded backlog.
        if (nowUs - audioUs > 200_000) audioUs = nowUs - 100_000
        while (audioUs <= nowUs && feedAudio(false)) audioUs += 10_000
        if (nowUs - videoUs >= 65_000) {
            video.draw(nowUs)
            videoUs = nowUs
        }
        check(muxing || nowUs < 5_000_000) { "Encoder startup timed out" }
        if (nowUs >= nextStorageCheck) {
            nextStorageCheck = nowUs + 2_000_000L
            return output.usableSpace > 8L * 1024 * 1024
        }
        return true
    }

    private fun feedAudio(end: Boolean): Boolean {
        val codec = checkNotNull(aac.encoder)
        val index = codec.dequeueInputBuffer(if (end) 5000L else 0L)
        if (index < 0) return false
        if (end) {
            codec.queueInputBuffer(index, 0, 0, audioUs, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
        } else {
            val buffer = checkNotNull(codec.getInputBuffer(index)).order(ByteOrder.nativeOrder())
            val samples = audio.read()
            buffer.asShortBuffer().put(samples)
            codec.queueInputBuffer(index, 0, samples.size * 2, audioUs, 0)
        }
        return true
    }

    private fun drain(track: Track, waitUs: Long = 0) {
        if (track.ended) return
        val codec = checkNotNull(track.encoder)
        val output = checkNotNull(muxer)
        while (true) {
            val info = MediaCodec.BufferInfo()
            val index = codec.dequeueOutputBuffer(info, waitUs)
            if (index == MediaCodec.INFO_TRY_AGAIN_LATER) return
            if (index == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                check(track.index == -1)
                track.index = output.addTrack(codec.outputFormat)
                if (avc.index >= 0 && aac.index >= 0) {
                    output.start()
                    muxing = true
                    for (sample in pending) write(sample)
                    pending.clear()
                }
                continue
            }
            if (index < 0) continue
            try {
                if (info.size > 0 && (info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG) == 0) {
                    val data = checkNotNull(codec.getOutputBuffer(index))
                    if (muxing) {
                        write(Sample(track, data, info))
                    } else {
                        // Audio and video report their output formats at different times.
                        check(pending.size < 256)
                        data.position(info.offset)
                        data.limit(info.offset + info.size)
                        val saved = ByteBuffer.allocateDirect(info.size)
                        saved.put(data)
                        saved.flip()
                        info.offset = 0
                        pending.add(Sample(track, saved, info))
                    }
                }
                if ((info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) {
                    track.ended = true
                    return
                }
            } finally {
                codec.releaseOutputBuffer(index, false)
            }
        }
    }

    private fun write(sample: Sample) {
        val (track, data, info) = sample
        info.presentationTimeUs = maxOf(track.lastUs + 1, info.presentationTimeUs)
        checkNotNull(muxer).writeSampleData(track.index, data, info)
        track.lastUs = info.presentationTimeUs
    }

    fun finish() {
        val timeout = SystemClock.elapsedRealtime() + 5000L
        try {
            checkNotNull(avc.encoder).signalEndOfInputStream()
            var sent = false
            while (!avc.ended || !aac.ended) {
                check(SystemClock.elapsedRealtime() < timeout) { "Codec drain timed out" }
                if (!sent) sent = feedAudio(true)
                drain(avc, 5000)
                drain(aac, 5000)
            }
            check(muxing && avc.lastUs >= 0 && aac.lastUs >= 0)
            muxing = false
            checkNotNull(muxer).stop()
        } finally {
            release()
        }
    }

    fun release() {
        if (released) return
        released = true
        video.release()
        for (track in listOf(avc, aac)) {
            runCatching { track.encoder?.stop() }
            runCatching { track.encoder?.release() }
        }
        runCatching { surface?.release() }
        if (muxing) runCatching { muxer?.stop() }
        runCatching { muxer?.release() }
        pending.clear()
    }
}
