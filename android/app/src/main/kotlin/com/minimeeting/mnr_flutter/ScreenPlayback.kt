package com.minimeeting.mnr_flutter

import android.content.Context
import android.media.projection.MediaProjection
import android.os.Build
import android.os.Handler
import android.os.Looper
import com.cloudwebrtc.webrtc.FlutterWebRTCPlugin
import com.cloudwebrtc.webrtc.GetUserMediaImpl
import com.cloudwebrtc.webrtc.MethodCallHandlerImpl
import com.cloudwebrtc.webrtc.OrientationAwareScreenCapturer
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** Borrow the existing projection. Only flutter_webrtc may start or stop it. */
internal class ScreenPlayback(private val engine: FlutterEngine, private val context: Context) {
    private val channel = MethodChannel(engine.dartExecutor.binaryMessenger, "mmr/screen_playback")
    private val main = Handler(Looper.getMainLooper())
    private var videoId: String? = null
    private var projection: MediaProjection? = null
    private var callback: MediaProjection.Callback? = null
    private var audioAllowed = false
    private var peer: PlaybackPeer? = null

    init {
        channel.setMethodCallHandler(::handle)
    }

    // flutter_webrtc 1.8.0 has no projection accessor. Fail closed if its
    // internals change, leaving video and track.onEnded with the plugin.
    private fun projectionFor(id: String): MediaProjection {
        val plugin = engine.plugins.get(FlutterWebRTCPlugin::class.java)
        val handler = FlutterWebRTCPlugin::class.java.getDeclaredField("methodCallHandler")
            .apply { isAccessible = true }.get(plugin) as MethodCallHandlerImpl
        val media = MethodCallHandlerImpl::class.java.getDeclaredField("getUserMediaImpl")
            .apply { isAccessible = true }.get(handler) as GetUserMediaImpl
        val info = requireNotNull(media.getCapturerInfo(id))
        check(info.isScreenCapture)
        return OrientationAwareScreenCapturer::class.java.getDeclaredField("mediaProjection")
            .apply { isAccessible = true }.get(info.capturer) as MediaProjection
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        val video = call.argument<String>("videoId")
        val id = call.argument<Int>("peer")
        try {
            require(!video.isNullOrEmpty())
            if (call.method == "attach") {
                detach()
                val capture = projectionFor(video)
                val stop = object : MediaProjection.Callback() {
                    override fun onStop() {
                        if (callback !== this) return
                        detach()
                        channel.invokeMethod("ended", mapOf("videoId" to video))
                    }
                }
                capture.registerCallback(stop, main)
                callback = stop
                projection = capture
                videoId = video
                val audio = call.argument<Boolean>("audio") == true
                audioAllowed = Build.VERSION.SDK_INT >= 29 && audio
                return result.success(!audio || audioAllowed)
            }
            check(videoId == video)
            when (call.method) {
                "offer" -> {
                    check(audioAllowed && id != null && Build.VERSION.SDK_INT >= 29)
                    peer?.close()
                    val next = PlaybackPeer(id, main) {
                        if (videoId == video && peer?.id == id) {
                            peer?.close()
                            peer = null
                            channel.invokeMethod("failed", mapOf("videoId" to video, "peer" to id))
                        }
                    }
                    peer = next
                    next.offer(context, requireNotNull(projection),
                        call.argument<List<Map<String, Any?>>>("ice").orEmpty(),
                        call.argument<Boolean>("relay") == true, result)
                }
                "answer" -> {
                    val current = requireNotNull(peer)
                    check(current.id == id)
                    current.answer(requireNotNull(call.argument<String>("sdp")), result)
                }
                "closePeer" -> {
                    if (peer?.id == id) {
                        peer?.close()
                        peer = null
                    }
                    result.success(null)
                }
                "detach" -> {
                    detach()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        } catch (e: Exception) {
            if (videoId == video && peer?.id == id) {
                peer?.close()
                peer = null
            }
            result.error("SCREEN_PLAYBACK", e.javaClass.simpleName, null)
        }
    }

    private fun detach() {
        videoId = null
        audioAllowed = false
        callback?.let { runCatching { projection?.unregisterCallback(it) } }
        callback = null
        projection = null
        peer?.close()
        peer = null
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
        detach()
    }
}
