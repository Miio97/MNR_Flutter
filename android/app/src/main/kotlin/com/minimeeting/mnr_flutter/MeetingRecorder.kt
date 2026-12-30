package com.minimeeting.mnr_flutter

import android.os.Handler
import android.os.HandlerThread
import android.os.Looper
import com.cloudwebrtc.webrtc.FlutterWebRTCPlugin
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

/** Owns a single recording in this engine. A background Flutter engine must not supply tracks. */
internal class MeetingRecorder(private val engine: FlutterEngine, private val dataDir: String) {
    private val main = Handler(Looper.getMainLooper())
    private val channel = MethodChannel(engine.dartExecutor.binaryMessenger, "mmr/room_recorder")
    private var current: Session? = null

    init { channel.setMethodCallHandler(::handle) }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        val id = call.argument<Number>("id")?.toLong()
        if (id == null) return result.error("INVALID_SESSION", null, null)
        val sources = call.argument<List<Map<String, String>>>("sources").orEmpty()
        val session = current
        if (call.method == "start") {
            if (session != null) return result.error("BUSY", null, null)
            val plugin = engine.plugins.get(FlutterWebRTCPlugin::class.java) as? FlutterWebRTCPlugin
                ?: return result.error("NO_WEBRTC", null, null)
            try {
                val file = File(requireNotNull(call.argument<String>("path"))).canonicalFile
                require(file.path.startsWith(File(dataDir).canonicalPath + File.separator) &&
                    file.parentFile?.name == "videos" && file.name.startsWith(".capture_") &&
                    file.extension == "mp4" && file.isFile && file.length() == 0L)
                val recording = Session(id, file, plugin, sources)
                current = recording
                recording.start(sources, result)
            } catch (_: Exception) {
                current?.stop(null)
                result.error("CAPTURE_START_FAILED", null, null)
            }
            return
        }
        if (session == null || session.id != id || session.stopping) {
            return result.error("INVALID_SESSION", null, null)
        }
        when (call.method) {
            "stop" -> session.stop(result)
            "pause" -> session.pause(result)
            "resume" -> session.resume(sources, result)
            "update" -> {
                session.update(sources)
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
        current?.stop(null)
    }

    private inner class Session(
        val id: Long, file: File, plugin: FlutterWebRTCPlugin, initial: List<Map<String, String>>
    ) {
        private val thread = HandlerThread("RoomMp4").apply { start() }
        private val worker = Handler(thread.looper)
        private val video = RoomVideo(plugin, initial)
        private val audio = RoomAudio(plugin)
        private val mp4 = RoomMp4(file, video, audio)
        @Volatile var stopping = false
        @Volatile private var paused = false
        @Volatile private var failed = false
        private var opening = true
        private var latest = emptyList<Map<String, String>>()

        fun update(sources: List<Map<String, String>>) {
            if (paused || stopping || failed) return
            if (opening) {
                latest = sources
                return
            }
            audio.update(sources.filter { it["kind"] == "AUDIO" || it["kind"] == "SCREEN_AUDIO" })
            video.update(sources)
        }

        private fun detach() {
            audio.clear()
            video.update(emptyList())
        }

        fun start(sources: List<Map<String, String>>, result: MethodChannel.Result) {
            latest = sources
            worker.post {
                try {
                    mp4.open()
                    main.post attach@{
                        if (stopping) return@attach
                        // Attach only after codec warm-up. Mute and roster changes during
                        // initialization are reflected in the latest list of track handles.
                        opening = false
                        update(latest)
                        latest = emptyList()
                        worker.post {
                            try {
                                mp4.begin()
                                main.post { result.success(null) }
                                worker.post(tick)
                            } catch (_: Exception) {
                                abortStart(result)
                            }
                        }
                    }
                } catch (_: Exception) {
                    abortStart(result)
                }
            }
        }

        private fun abortStart(result: MethodChannel.Result) {
            failed = true
            mp4.release()
            main.post {
                detach()
                if (current === this) current = null
                result.error("CAPTURE_START_FAILED", null, null)
            }
            thread.quitSafely()
        }

        private val tick = object : Runnable {
            override fun run() {
                if (paused || stopped()) return
                try {
                    if (mp4.tick()) {
                        worker.postDelayed(this, 9L)
                        return
                    }
                } catch (_: Exception) {
                    failed = true
                    mp4.release()
                }
                // Low space can still finalize a valid recording. A codec failure cannot.
                main.post {
                    if (!stopping && current === this@Session) {
                        detach()
                        channel.invokeMethod("failed", id)
                    }
                }
            }
        }

        private fun stopped() = stopping || failed

        fun pause(result: MethodChannel.Result) {
            paused = true
            detach()
            worker.removeCallbacks(tick)
            worker.post {
                mp4.pause()
                main.post { result.success(null) }
            }
        }

        fun resume(sources: List<Map<String, String>>, result: MethodChannel.Result) {
            paused = false
            update(sources)
            worker.post {
                mp4.resume()
                worker.removeCallbacks(tick)
                worker.post(tick)
                main.post { result.success(null) }
            }
        }

        fun stop(result: MethodChannel.Result?) {
            if (stopping) return
            stopping = true
            detach()
            worker.removeCallbacks(tick)
            worker.post {
                val saved = !failed && runCatching { mp4.finish() }.isSuccess
                main.post {
                    if (current === this) current = null
                    if (saved) result?.success(null)
                    else result?.error("CAPTURE_WRITE_FAILED", null, null)
                }
                thread.quitSafely()
            }
        }
    }
}
