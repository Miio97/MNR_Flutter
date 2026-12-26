package com.minimeeting.mnr_flutter

import com.cloudwebrtc.webrtc.FlutterWebRTCPlugin
import com.cloudwebrtc.webrtc.audio.LocalAudioTrack
import org.webrtc.AudioTrack
import org.webrtc.AudioTrackSink
import java.nio.ByteBuffer
import java.nio.ByteOrder

/** Taps the meeting's existing WebRTC tracks. Never opens or enables a microphone. */
internal class RoomAudio(private val plugin: FlutterWebRTCPlugin) {
    // Main thread replaces the snapshot. Each WebRTC callback has its own short PCM queue.
    @Volatile private var inputs = emptyMap<String, Input>()

    fun update(sources: List<Map<String, String>>) {
        val previous = inputs
        val next = mutableMapOf<String, Input>()
        for (source in sources) {
            val key = source["key"] ?: continue
            val id = source["trackId"] ?: continue
            val peer = source["peerConnectionId"] ?: continue
            if (key in next || id.isEmpty()) continue
            val old = previous[key]
            if (old != null && old.id == id && old.peer == peer && !old.track.isDisposed) {
                next[key] = old
            } else {
                attach(id, peer)?.let { next[key] = it }
            }
        }
        inputs = next
        for ((key, input) in previous) {
            if (next[key] !== input) input.detach()
        }
    }

    fun clear() = update(emptyList())

    private fun attach(id: String, peer: String): Input? {
        try {
            // flutter_webrtc delivers the local capture samples via its LocalAudioTrack
            // wrapper. Native AudioTrack sinks receive the decoded remote audio.
            val local = if (peer.isEmpty()) plugin.getLocalTrack(id) as? LocalAudioTrack else null
            val track = if (peer.isEmpty()) local?.track else plugin.getTrackForId(id, peer)
            if (track !is AudioTrack || track.isDisposed || !track.enabled()) return null
            val input = Input(id, peer, track, local)
            if (local != null) local.addSink(input) else track.addSink(input)
            return input
        } catch (_: RuntimeException) {
            // The peer can disappear between onTrack and the platform channel call.
            return null
        }
    }

    /** Encoder clock: consume 10 ms of 48 kHz mono including silence on underrun. */
    fun read(): ShortArray {
        val mix = IntArray(480)
        for (input in inputs.values) input.addTo(mix)
        return ShortArray(mix.size) { mix[it].coerceIn(-32768, 32767).toShort() }
    }

    private class Input(
        val id: String,
        val peer: String,
        val track: AudioTrack,
        private val local: LocalAudioTrack?,
    ) : AudioTrackSink {
        // Bound latency to 200 ms even if the video encoder stalls.
        private val pcm = ShortArray(480 * 20)
        private var head = 0
        private var count = 0
        private var closed = false

        fun detach() {
            synchronized(this) {
                closed = true
                count = 0
            }
            // Never hold the PCM lock across a sink removal, which may wait for onData.
            try {
                if (local != null) local.removeSink(this)
                else if (!track.isDisposed) track.removeSink(this)
            } catch (_: RuntimeException) {
                // WebRTC already disposed the receiver.
            }
        }

        @Synchronized
        override fun onData(
            buffer: ByteBuffer,
            bitsPerSample: Int,
            sampleRate: Int,
            channels: Int,
            frames: Int,
            timestamp: Long,
        ) {
            if (closed || bitsPerSample != 16 || channels !in 1..2 || sampleRate !in 8000..192000) return
            if (frames !in 1..(sampleRate / 10) || buffer.remaining() < frames * channels * 2) return
            // The callback owns the bytes. Downmix and resample before it returns.
            val data = buffer.duplicate().order(ByteOrder.nativeOrder()).asShortBuffer()
            fun mono(index: Int): Int = if (channels == 1) data[index].toInt()
                else (data[2 * index].toInt() + data[2 * index + 1]) / 2
            val samples = (frames * 48000 + sampleRate / 2) / sampleRate
            for (i in 0 until samples) {
                val pos = i * sampleRate
                val index = pos / 48000
                val fraction = pos % 48000
                val a = mono(index)
                val value = if (fraction == 0 || index + 1 >= frames) a else {
                    val b = mono(index + 1)
                    (a * (48000 - fraction) + b * fraction) / 48000
                }
                pcm[(head + count) % pcm.size] = value.toShort()
                if (count < pcm.size) count++ else head = (head + 1) % pcm.size
            }
        }

        @Synchronized
        fun addTo(mix: IntArray) {
            val size = minOf(mix.size, count)
            for (i in 0 until size) {
                mix[i] += pcm[head].toInt()
                head = (head + 1) % pcm.size
            }
            count -= size
        }
    }
}
