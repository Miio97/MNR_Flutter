package com.minimeeting.mnr_flutter

import android.graphics.*
import kotlin.math.min
import kotlin.math.roundToInt

internal typealias Source = Map<String, String>

internal fun Source.number(name: String, fallback: Float = 0f): Float =
    get(name)?.toFloatOrNull()?.takeIf { it.isFinite() } ?: fallback

/** Map Flutter logical pixels into a fixed MP4 frame. Reflow on rotation without
 * stretching faces or cropping a presentation. */
internal class RecordingStage(val width: Int, val height: Int, stage: Source) {
    private val presentation = stage["layout"] == "presentation"
    private val w = stage.number("width", width.toFloat()).coerceAtLeast(1f)
    private val h = stage.number("height", height.toFloat()).coerceAtLeast(1f)
    private val scale = min(width / w, height / h)
    private val dx = (width - w * scale) / 2
    private val dy = (height - h * scale) / 2
    private val viewport = RectF(dx, dy, width - dx, height - dy)

    fun box(tile: Source): Rect {
        val x = dx + scale * tile.number("x")
        val y = dy + scale * tile.number("y")
        return Rect(x.roundToInt(), y.roundToInt(),
            (x + scale * tile.number("w", w)).roundToInt(),
            (y + scale * tile.number("h", h)).roundToInt())
    }

    private fun microphone(canvas: Canvas, paint: Paint, cx: Float, cy: Float, muted: Boolean) {
        paint.color = if (muted) 0xfffda4a6.toInt() else 0xff79fbd0.toInt()
        canvas.drawRoundRect(cx - 2 * scale, cy - 6 * scale, cx + 2 * scale,
            cy + scale, 2 * scale, 2 * scale, paint)
        paint.style = Paint.Style.STROKE
        paint.strokeWidth = scale
        canvas.drawArc(cx - 4 * scale, cy - 5 * scale, cx + 4 * scale,
            cy + 3 * scale, 0f, 180f, false, paint)
        canvas.drawLine(cx, cy + 3 * scale, cx, cy + 6 * scale, paint)
        if (muted) canvas.drawLine(cx - 6 * scale, cy - 6 * scale, cx + 6 * scale, cy + 6 * scale, paint)
        paint.style = Paint.Style.FILL
    }

    // A single line keeps the slide readable when nobody is sending video.
    private fun participantLabel(canvas: Canvas, paint: Paint, rect: RectF, tile: Source) {
        val center = rect.centerY()
        val r = min(11f * scale, rect.height() * .38f)
        val x = rect.left + 6 * scale + r
        canvas.drawColor(0xff1c333a.toInt())
        paint.color = 0xffccf5e6.toInt()
        canvas.drawCircle(x, center, r, paint)
        paint.color = 0xff00684f.toInt()
        paint.textSize = r
        paint.typeface = Typeface.DEFAULT_BOLD
        paint.textAlign = Paint.Align.CENTER
        canvas.drawText(tile["initial"].orEmpty(), x,
            center - (paint.ascent() + paint.descent()) / 2, paint)
        paint.textSize = 12 * scale
        paint.typeface = Typeface.DEFAULT
        paint.textAlign = Paint.Align.LEFT
        paint.color = Color.WHITE
        val left = x + r + 6 * scale
        val label = tile["label"].orEmpty()
        val room = (rect.right - left - 24 * scale).coerceAtLeast(0f)
        val length = paint.breakText(label, true, room, null)
        canvas.drawText(label, 0, length, left,
            center - (paint.ascent() + paint.descent()) / 2, paint)
        microphone(canvas, paint, rect.right - 12 * scale, center, tile["muted"] == "true")
    }

    // One premultiplied overlay per layout change, never one bitmap per video frame.
    fun overlay(tiles: List<Source>): Bitmap {
        val image = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(image)
        canvas.drawColor(if (presentation) 0xff0a1a1f.toInt() else 0xffeef6f4.toInt())
        canvas.scale(1f, -1f, 0f, height / 2f)
        canvas.clipRect(viewport)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG)
        for (tile in tiles) {
            val rect = RectF(box(tile))
            if (rect.isEmpty) continue
            val radius = tile.number("radius") * scale
            val screen = tile["kind"] == "SCREEN"
            val live = tile["trackId"] != null
            val compact = !live && tile["compact"] == "true"
            val clip = Path().apply { addRoundRect(rect, radius, radius, Path.Direction.CW) }
            canvas.save()
            canvas.clipPath(clip)
            if (live) {
                canvas.drawColor(Color.TRANSPARENT, PorterDuff.Mode.CLEAR)
            } else if (screen) {
                canvas.drawColor(Color.BLACK)
            } else if (compact) {
                participantLabel(canvas, paint, rect, tile)
            } else {
                canvas.drawColor(if (presentation) 0xff1c333a.toInt() else Color.WHITE)
                val r = min(46f * scale, min(rect.width(), rect.height()) * .275f)
                paint.color = 0xffdcf6ed.toInt()
                canvas.drawCircle(rect.centerX(), rect.centerY(), r, paint)
                paint.color = 0xff007a5d.toInt()
                paint.textSize = r * .8f
                paint.typeface = Typeface.DEFAULT_BOLD
                paint.textAlign = Paint.Align.CENTER
                canvas.drawText(tile["initial"].orEmpty(), rect.centerX(),
                    rect.centerY() - (paint.ascent() + paint.descent()) / 2, paint)
            }
            if (!screen && !compact) {
                val small = tile["small"] == "true"
                val bottom = rect.bottom
                val top = bottom - 44f * scale
                paint.shader = LinearGradient(0f, top, 0f, bottom, Color.TRANSPARENT,
                    0xdd000000.toInt(), Shader.TileMode.CLAMP)
                canvas.drawRect(rect.left, top, rect.right, bottom, paint)
                paint.shader = null
                val padding = (if (small) 5f else 8f) * scale
                val left = rect.left + padding
                val text = tile["label"].orEmpty()
                paint.textAlign = Paint.Align.LEFT
                paint.typeface = Typeface.DEFAULT
                paint.textSize = (if (small) 10f else 11f) * scale
                val mark = if (small) 0f else 15f * scale
                val length = paint.breakText(text, true, (rect.width() - 4 * padding - mark).coerceAtLeast(0f), null)
                val textWidth = paint.measureText(text, 0, length)
                paint.color = 0xc7090f13.toInt()
                canvas.drawRoundRect(left, bottom - 29 * scale, left + 2 * padding + mark + textWidth,
                    bottom - 7 * scale, 8 * scale, 8 * scale, paint)
                if (!small) {
                    val cx = left + padding + 5 * scale
                    val cy = bottom - 18 * scale
                    microphone(canvas, paint, cx, cy, tile["muted"] == "true")
                }
                paint.color = Color.WHITE
                canvas.drawText(text, 0, length, left + padding + mark, bottom - 14 * scale, paint)
            }
            canvas.restore()
            if (screen) continue
            val active = tile["active"] == "true"
            paint.style = Paint.Style.STROKE
            paint.strokeWidth = scale * (if (active) 2 else 1)
            paint.color = if (active) 0xff10b981.toInt() else 0x24142c31
            canvas.drawPath(clip, paint)
            paint.style = Paint.Style.FILL
        }
        return image
    }
}
