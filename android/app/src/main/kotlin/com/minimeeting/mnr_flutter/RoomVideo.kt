package com.minimeeting.mnr_flutter

import android.graphics.Rect
import android.opengl.GLES20 as GL
import android.opengl.GLUtils
import android.opengl.Matrix
import android.view.Surface
import com.cloudwebrtc.webrtc.FlutterWebRTCPlugin
import com.cloudwebrtc.webrtc.utils.EglUtils
import org.webrtc.EglBase
import org.webrtc.GlRectDrawer
import org.webrtc.GlTextureFrameBuffer
import org.webrtc.GlUtil
import org.webrtc.VideoFrame
import org.webrtc.VideoFrameDrawer
import org.webrtc.VideoSink
import org.webrtc.VideoTrack
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/** One retained frame at most. Release after drawing so texture producers can continue. */
private class Feed(val source: Map<String, String>, private val track: VideoTrack?) : VideoSink {
    private var closed = false
    private var latest: VideoFrame? = null
    init { track?.addSink(this) }

    @Synchronized override fun onFrame(frame: VideoFrame) {
        if (closed) return
        latest?.release()
        frame.retain()
        latest = frame
    }

    @Synchronized fun take(): VideoFrame? = latest.also { latest = null }

    fun close() {
        synchronized(this) {
            closed = true
            take()?.release()
        }
        track?.let { if (!it.isDisposed) runCatching { it.removeSink(this) } }
    }
}

/** Track attachment runs on Flutter's platform thread. EGL stays on the encoder thread. */
internal class RoomVideo(private val plugin: FlutterWebRTCPlugin, initial: List<Source>) {
    private val portrait = initial.firstOrNull { it["kind"] == "STAGE" }?.let {
        it.number("height") > it.number("width")
    } == true
    val width = if (portrait) 720 else 1280
    val height = if (portrait) 1280 else 720

    private data class Tile(val source: Source, val feed: Feed?)
    private data class Scene(val stage: Source, val tiles: List<Tile>)
    @Volatile private var scene = Scene(emptyMap(), emptyList())
    private var layout: Scene? = null
    private var boxes = emptyList<Rect>()
    private var egl: EglBase? = null
    private var overlay: GlTextureFrameBuffer? = null
    private val cache = mutableMapOf<Feed, GlTextureFrameBuffer>()
    private val frameDrawer = VideoFrameDrawer()
    private val drawer = GlRectDrawer()
    private val identity = FloatArray(16).also { Matrix.setIdentityM(it, 0) }
    private val mirror = FloatArray(16).also {
        Matrix.setIdentityM(it, 0)
        Matrix.translateM(it, 0, 1f, 0f, 0f)
        Matrix.scaleM(it, 0, -1f, 1f, 1f)
    }

    fun update(sources: List<Source>) {
        val stage = sources.firstOrNull { it["kind"] == "STAGE" }.orEmpty()
        val visible = sources.filter { it["kind"] == "VIDEO" || it["kind"] == "SCREEN" }
        val old = scene
        if (stage == old.stage && visible == old.tiles.map { it.source }) return
        val previous = old.tiles.mapNotNull { it.feed }.distinct()
        val feeds = mutableMapOf<Pair<String, String?>, Feed?>()
        val next = visible.map { source ->
            val id = source["trackId"]
            val peer = source["peerConnectionId"]
            val feed = if (id == null) null else feeds.getOrPut(id to peer) {
                previous.firstOrNull {
                    it.source["trackId"] == id && it.source["peerConnectionId"] == peer
                } ?: try {
                    val track = plugin.getTrackForId(id, peer?.ifEmpty { null }) as? VideoTrack
                    track?.takeUnless { it.isDisposed }?.let { Feed(source, it) }
                } catch (_: RuntimeException) {
                    null // Receiver was removed during a layout change.
                }
            }
            Tile(source, feed)
        }
        scene = Scene(stage, next)
        previous.filterNot { it in feeds.values }.forEach { it.close() }
    }

    fun open(surface: Surface) {
        val context = EglBase.create(EglUtils.getRootEglBaseContext(), EglBase.CONFIG_RECORDABLE)
        egl = context
        context.createSurface(surface)
        context.makeCurrent()
        overlay = GlTextureFrameBuffer(GL.GL_RGBA).also { it.setSize(width, height) }
    }

    private fun layout(current: Scene, target: GlTextureFrameBuffer) {
        val stage = RecordingStage(width, height, current.stage)
        val tiles = current.tiles.map { it.source }
        boxes = tiles.map(stage::box)
        val keep = current.tiles.mapNotNull { it.feed }.toSet()
        for (feed in cache.keys - keep) cache.remove(feed)?.release()
        val image = stage.overlay(tiles)
        try {
            GL.glBindTexture(GL.GL_TEXTURE_2D, target.textureId)
            GLUtils.texSubImage2D(GL.GL_TEXTURE_2D, 0, 0, 0, image)
            GL.glBindTexture(GL.GL_TEXTURE_2D, 0)
        } finally {
            image.recycle()
        }
        layout = current
    }

    // Keep a texture per track, not a retained WebRTC frame. The small floating
    // tile must survive redraws of the speaker even when its camera is idle.
    private fun refresh(feed: Feed) {
        val frame = feed.take() ?: return
        try {
            val texture = cache.getOrPut(feed) { GlTextureFrameBuffer(GL.GL_RGBA) }
            val scale = min(1.0, 1280.0 / max(frame.rotatedWidth, frame.rotatedHeight))
            texture.setSize(max(1, (frame.rotatedWidth * scale).roundToInt()),
                max(1, (frame.rotatedHeight * scale).roundToInt()))
            GL.glBindFramebuffer(GL.GL_FRAMEBUFFER, texture.frameBufferId)
            frameDrawer.drawFrame(frame, drawer, null, 0, 0, texture.width, texture.height)
        } finally {
            frame.release()
        }
    }

    fun draw(timeUs: Long) {
        val target = checkNotNull(overlay)
        val current = scene
        if (layout !== current) layout(current, target)
        current.tiles.mapNotNull { it.feed }.distinct().forEach(::refresh)
        GL.glBindFramebuffer(GL.GL_FRAMEBUFFER, 0)
        GL.glClearColor(0.04f, 0.1f, 0.12f, 1f)
        GL.glClear(GL.GL_COLOR_BUFFER_BIT)
        GL.glEnable(GL.GL_SCISSOR_TEST)
        current.tiles.forEachIndexed { index, tile ->
            val box = boxes[index]
            if (box.isEmpty || tile.source["trackId"] == null) return@forEachIndexed
            GL.glScissor(box.left, height - box.bottom, box.width(), box.height())
            GL.glClear(GL.GL_COLOR_BUFFER_BIT)
            val tex = cache[tile.feed] ?: return@forEachIndexed
            val sx = box.width().toDouble() / tex.width
            val sy = box.height().toDouble() / tex.height
            val scale = if (tile.source["kind"] == "SCREEN") min(sx, sy) else max(sx, sy)
            val w = (tex.width * scale).roundToInt()
            val h = (tex.height * scale).roundToInt()
            drawer.drawRgb(tex.textureId, if (tile.source["mirror"] == "true") mirror else identity,
                tex.width, tex.height, box.centerX() - w / 2, height - box.centerY() - h / 2, w, h)
        }
        GL.glDisable(GL.GL_SCISSOR_TEST)
        GL.glEnable(GL.GL_BLEND)
        GL.glBlendFunc(GL.GL_ONE, GL.GL_ONE_MINUS_SRC_ALPHA)
        drawer.drawRgb(target.textureId, identity, width, height, 0, 0, width, height)
        GL.glDisable(GL.GL_BLEND)
        GlUtil.checkNoGLES2Error("Room recording")
        checkNotNull(egl).swapBuffers(timeUs * 1000L)
    }

    fun release() {
        cache.values.forEach { runCatching { it.release() } }
        cache.clear()
        runCatching { overlay?.release() }
        runCatching { drawer.release() }
        runCatching { frameDrawer.release() }
        runCatching { egl?.release() }
    }
}
