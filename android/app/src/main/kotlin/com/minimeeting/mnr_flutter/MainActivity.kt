package com.minimeeting.mnr_flutter

import android.Manifest
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.media.MediaMetadataRetriever
import androidx.annotation.Keep
import com.cloudwebrtc.webrtc.FlutterWebRTCPlugin
import com.cloudwebrtc.webrtc.video.LocalVideoTrack
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    companion object {
        // WorkManager also registers flutter_webrtc. Only the UI engine owns the camera.
        private val cameraOwners = ConcurrentHashMap<Long, FlutterWebRTCPlugin>()

        @Keep
        @JvmStatic
        fun cameraTrack(engineId: Long, trackId: String): LocalVideoTrack? =
            cameraOwners[engineId]?.getLocalTrack(trackId) as? LocalVideoTrack
    }

    private var pending: MethodChannel.Result? = null
    private val mediaExecutor = Executors.newSingleThreadExecutor()
    private var recording: MeetingRecorder? = null
    private var assistant: AssistantAudioBridge? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        (flutterEngine.plugins.get(FlutterWebRTCPlugin::class.java) as? FlutterWebRTCPlugin)?.let {
            cameraOwners[flutterEngine.engineId] = it
        }
        recording = MeetingRecorder(flutterEngine, applicationInfo.dataDir)
        assistant = AssistantAudioBridge(flutterEngine, applicationContext)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "mmr/camera")
            .setMethodCallHandler { call, result ->
                when {
                    call.method != "request" -> result.notImplemented()
                    checkSelfPermission(Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED ->
                        result.success(true)
                    pending != null -> result.success(false)
                    else -> {
                        pending = result
                        requestPermissions(arrayOf(Manifest.permission.CAMERA), 804)
                    }
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "mmr/recording_media")
            .setMethodCallHandler { call, result ->
                if (call.method != "probeAndThumbnail") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val videoPath = call.argument<String>("videoPath")
                val thumbnailPath = call.argument<String>("thumbnailPath")
                val maxWidth = call.argument<Int>("maxWidth") ?: 480
                if (videoPath.isNullOrBlank()) {
                    result.error("INVALID_ARGS", "Missing videoPath", null)
                    return@setMethodCallHandler
                }
                mediaExecutor.execute {
                    val retriever = MediaMetadataRetriever()
                    try {
                        val videoFile = File(videoPath)
                        if (!videoFile.exists() || !videoFile.isFile) {
                            runOnUiThread {
                                result.error("FILE_MISSING", "Video file does not exist", null)
                            }
                            return@execute
                        }
                        retriever.setDataSource(videoPath)
                        val durationMs = retriever
                            .extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)
                            ?.toLongOrNull() ?: 0L
                        val hasVideo = retriever
                            .extractMetadata(MediaMetadataRetriever.METADATA_KEY_HAS_VIDEO)
                        val hasAudio = retriever
                            .extractMetadata(MediaMetadataRetriever.METADATA_KEY_HAS_AUDIO)
                        if (durationMs <= 0L && hasVideo == null && hasAudio == null) {
                            runOnUiThread {
                                result.error("INVALID_VIDEO", "Unsupported or corrupted video", null)
                            }
                            return@execute
                        }
                        val rawWidth = retriever
                            .extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH)
                            ?.toIntOrNull() ?: 0
                        val rawHeight = retriever
                            .extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT)
                            ?.toIntOrNull() ?: 0
                        val rotation = retriever
                            .extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION)
                            ?.toIntOrNull() ?: 0
                        val swapped = rotation == 90 || rotation == 270
                        val width = if (swapped) rawHeight else rawWidth
                        val height = if (swapped) rawWidth else rawHeight

                        var savedThumb: String? = null
                        if (!thumbnailPath.isNullOrBlank() && hasVideo != null) {
                            val frameUs = if (durationMs > 0L) {
                                minOf(500_000L, (durationMs * 1000L) / 3L)
                            } else {
                                0L
                            }
                            val frame = retriever.getFrameAtTime(
                                frameUs,
                                MediaMetadataRetriever.OPTION_CLOSEST_SYNC,
                            ) ?: retriever.frameAtTime
                            if (frame != null) {
                                val scaled = if (frame.width > maxWidth && maxWidth > 0) {
                                    val targetHeight = maxOf(
                                        1,
                                        (frame.height.toLong() * maxWidth / frame.width).toInt(),
                                    )
                                    Bitmap.createScaledBitmap(frame, maxWidth, targetHeight, true)
                                } else {
                                    frame
                                }
                                try {
                                    val outFile = File(thumbnailPath)
                                    outFile.parentFile?.mkdirs()
                                    FileOutputStream(outFile).use { stream ->
                                        scaled.compress(Bitmap.CompressFormat.JPEG, 82, stream)
                                        stream.flush()
                                    }
                                    if (outFile.exists() && outFile.length() > 0L) {
                                        savedThumb = outFile.absolutePath
                                    }
                                } catch (_: Exception) {
                                    savedThumb = null
                                } finally {
                                    if (scaled !== frame) {
                                        scaled.recycle()
                                    }
                                    frame.recycle()
                                }
                            }
                        }

                        val payload = hashMapOf<String, Any?>(
                            "durationMs" to durationMs,
                            "width" to width,
                            "height" to height,
                            "thumbnailPath" to savedThumb,
                        )
                        runOnUiThread { result.success(payload) }
                    } catch (e: Exception) {
                        runOnUiThread {
                            result.error("INVALID_VIDEO", e.message ?: "Failed to probe video", null)
                        }
                    } finally {
                        try {
                            retriever.release()
                        } catch (_: Exception) {
                        }
                    }
                }
            }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        cameraOwners.remove(flutterEngine.engineId)
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onDestroy() {
        assistant?.dispose()
        assistant = null
        recording?.dispose()
        recording = null
        mediaExecutor.shutdown()
        super.onDestroy()
    }

    override fun onRequestPermissionsResult(code: Int, permissions: Array<out String>, results: IntArray) {
        super.onRequestPermissionsResult(code, permissions, results)
        if (code == 804) {
            pending?.success(results.firstOrNull() == PackageManager.PERMISSION_GRANTED)
            pending = null
        }
    }
}
