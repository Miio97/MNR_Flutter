package com.minimeeting.mnr_flutter

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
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
internal class RoomVideo(private val plugin: FlutterWebRTCPlugin) {
    companion object {
        const val WIDTH = 1280
        const val HEIGHT = 720
    }

    @Volatile private var feeds = emptyList<Feed>()
    private var layout = emptyList<Feed>()
    private var tiles = emptyList<Rect>()
    private var egl: EglBase? = null
    private var buffer: GlTextureFrameBuffer? = null
    private val frameDrawer = VideoFrameDrawer()
    private val drawer = GlRectDrawer()
    private val identity = FloatArray(16).also { Matrix.setIdentityM(it, 0) }

    fun update(sources: List<Map<String, String>>) {
        val screen = sources.firstOrNull { it["kind"] == "SCREEN" }
        val selected = if (screen != null) listOf(screen) else sources.filter {
            it["kind"] == "VIDEO" || it["kind"] == "TITLE"
        }
        val previous = feeds
        val next = selected.map { source ->
            previous.firstOrNull { it.source == source } ?: run {
                val id = source["trackId"]
                val peer = source["peerConnectionId"]?.ifEmpty { null }
                try {
                    val track = if (id == null) null else plugin.getTrackForId(id, peer) as? VideoTrack
                    Feed(source, track?.takeUnless { it.isDisposed })
                } catch (_: RuntimeException) {
                    Feed(source, null) // Receiver was just removed.
                }
            }
        }
        if (previous != next) {
            feeds = next
            previous.filterNot { it in next }.forEach { it.close() }
        }
    }

    fun open(surface: Surface) {
        val context = EglBase.create(EglUtils.getRootEglBaseContext(), EglBase.CONFIG_RECORDABLE)
        egl = context
        context.createSurface(surface)
        context.makeCurrent()
        buffer = GlTextureFrameBuffer(GL.GL_RGBA).also { it.setSize(WIDTH, HEIGHT) }
    }

    // Paint the backdrop only when the roster changes. The persistent framebuffer
    // holds the last frame of each tile even with different source frame rates.
    private fun layout(feeds: List<Feed>, target: GlTextureFrameBuffer) {
        val cols = when (feeds.size) { 0, 1 -> 1; in 2..4 -> 2; in 5..9 -> 3; else -> 4 }
        val rows = ((feeds.size + cols - 1) / cols).coerceAtLeast(1)
        val width = WIDTH / cols
        val height = HEIGHT / rows
        val image = Bitmap.createBitmap(WIDTH, HEIGHT, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(image)
        canvas.drawColor(Color.rgb(11, 31, 36))
        canvas.scale(1f, -1f, 0f, HEIGHT / 2f)
        val text = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.rgb(185, 245, 220)
            textAlign = Paint.Align.CENTER
        }
        fun caption(value: String?, x: Float, y: Float, size: Float) {
            if (value.isNullOrEmpty()) return
            text.textSize = size
            val length = text.breakText(value, true, width - 32f, null)
            canvas.drawText(value, 0, length, x, y, text)
        }
        tiles = feeds.mapIndexed { index, feed ->
            val left = index % cols * width
            val top = index / cols * height
            val cx = left + width / 2f
            val cy = top + height / 2f
            val kind = feed.source["kind"]
            val label = feed.source["label"]
            if (kind == "TITLE") {
                caption("MINI MEETING ROOM", cx, cy - 72, 22f)
                caption(label, cx, cy, 44f)
                caption(feed.source["names"], cx, cy + 58, 25f)
            } else if (kind == "VIDEO") {
                caption(label, cx, top + height - 9f, 22f)
            }
            val gap = if (kind == "SCREEN") 0 else 3
            Rect(left + gap, top + gap, left + width - gap, top + height - gap * 11)
        }
        GL.glBindTexture(GL.GL_TEXTURE_2D, target.textureId)
        GLUtils.texSubImage2D(GL.GL_TEXTURE_2D, 0, 0, 0, image)
        GL.glBindTexture(GL.GL_TEXTURE_2D, 0)
        image.recycle()
        layout = feeds
    }

    fun draw(timeUs: Long) {
        val target = checkNotNull(buffer)
        val current = feeds
        if (layout !== current || tiles.isEmpty()) layout(current, target)
        GL.glBindFramebuffer(GL.GL_FRAMEBUFFER, target.frameBufferId)
        current.forEachIndexed { index, source ->
            val frame = source.take() ?: return@forEachIndexed
            try {
                val box = tiles[index]
                val scale = min(box.width().toDouble() / frame.rotatedWidth, box.height().toDouble() / frame.rotatedHeight)
                val width = (frame.rotatedWidth * scale).roundToInt()
                val height = (frame.rotatedHeight * scale).roundToInt()
                GL.glEnable(GL.GL_SCISSOR_TEST)
                GL.glScissor(box.left, HEIGHT - box.bottom, box.width(), box.height())
                GL.glClearColor(0.04f, 0.1f, 0.12f, 1f)
                GL.glClear(GL.GL_COLOR_BUFFER_BIT)
                GL.glDisable(GL.GL_SCISSOR_TEST)
                frameDrawer.drawFrame(frame, drawer, null,
                    box.centerX() - width / 2, HEIGHT - box.centerY() - height / 2, width, height)
            } finally {
                frame.release()
            }
        }
        GL.glBindFramebuffer(GL.GL_FRAMEBUFFER, 0)
        drawer.drawRgb(target.textureId, identity, WIDTH, HEIGHT, 0, 0, WIDTH, HEIGHT)
        GlUtil.checkNoGLES2Error("Room recording")
        checkNotNull(egl).swapBuffers(timeUs * 1000L)
    }

    fun release() {
        runCatching { buffer?.release() }
        runCatching { drawer.release() }
        runCatching { frameDrawer.release() }
        runCatching { egl?.release() }
    }
}
