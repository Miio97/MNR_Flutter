package com.minimeeting.mnr_flutter

import android.media.AudioManager
import android.media.ToneGenerator
import android.os.Handler
import android.os.Looper
import com.cloudwebrtc.webrtc.FlutterWebRTCPlugin
import com.cloudwebrtc.webrtc.audio.LocalAudioTrack
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.webrtc.AudioTrackSink
import org.webrtc.VideoSink
import org.webrtc.VideoTrack
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.concurrent.atomic.AtomicInteger
import kotlin.math.abs

/** Probes existing capture streams. Never opens a second input. */
internal class DeviceChecks(private val engine: FlutterEngine) : AudioTrackSink {
    private val main = Handler(Looper.getMainLooper())
    private val channel = MethodChannel(engine.dartExecutor.binaryMessenger, "mmr/device_checks")
    private val peak = AtomicInteger()
    private var input: LocalAudioTrack? = null
    private var tone: ToneGenerator? = null
    private var cancelProbe: (() -> Unit)? = null

    init {
        channel.setMethodCallHandler { call, result ->
            try {
                val plugin = engine.plugins.get(FlutterWebRTCPlugin::class.java) as? FlutterWebRTCPlugin
                val id = call.arguments as? String
                when (call.method) {
                    "video" -> {
                        val track = plugin?.getTrackForId(requireNotNull(id), null) as? VideoTrack
                        if (track == null || track.isDisposed) result.success(false)
                        else checkVideo(track, result)
                    }
                    "watch" -> {
                        stopMic()
                        input = plugin?.getLocalTrack(requireNotNull(id)) as? LocalAudioTrack
                        input?.addSink(this)
                        result.success(input != null)
                    }
                    "level" -> result.success(peak.getAndSet(0))
                    "stop" -> { stopMic(); result.success(null) }
                    "tone" -> {
                        tone?.release()
                        val test = ToneGenerator(AudioManager.STREAM_VOICE_CALL, 55)
                        tone = test
                        result.success(test.startTone(ToneGenerator.TONE_PROP_BEEP, 350))
                        main.postDelayed({
                            if (tone === test) { test.release(); tone = null }
                        }, 450)
                    }
                    else -> result.notImplemented()
                }
            } catch (_: RuntimeException) {
                result.error("DEVICE_UNAVAILABLE", null, null)
            }
        }
    }

    private fun checkVideo(track: VideoTrack, result: MethodChannel.Result) {
        cancelProbe?.invoke()
        var done = false
        lateinit var sink: VideoSink
        fun finish(ok: Boolean) {
            if (done) return
            done = true
            cancelProbe = null
            runCatching { if (!track.isDisposed) track.removeSink(sink) }
            result.success(ok)
        }
        sink = VideoSink { main.post { finish(true) } }
        track.addSink(sink)
        cancelProbe = { finish(false) }
        main.postDelayed({ finish(false) }, 3500)
    }

    override fun onData(buffer: ByteBuffer, bitsPerSample: Int, sampleRate: Int,
                        channels: Int, frames: Int, timestamp: Long) {
        if (bitsPerSample != 16) return
        val samples = buffer.duplicate().order(ByteOrder.nativeOrder()).asShortBuffer()
        var maximum = 0
        while (samples.hasRemaining()) maximum = maxOf(maximum, abs(samples.get().toInt()))
        if (maximum > peak.get()) peak.set(maximum)
    }

    private fun stopMic() {
        runCatching { input?.removeSink(this) }
        input = null
        peak.set(0)
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
        cancelProbe?.invoke()
        stopMic()
        tone?.release()
        tone = null
        main.removeCallbacksAndMessages(null)
    }
}
