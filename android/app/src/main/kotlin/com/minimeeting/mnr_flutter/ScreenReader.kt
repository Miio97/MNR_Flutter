package com.minimeeting.mnr_flutter

import android.content.Intent
import android.graphics.*
import android.net.Uri
import android.os.Handler
import android.os.Looper
import com.cloudwebrtc.webrtc.FlutterWebRTCPlugin
import com.google.mlkit.vision.barcode.BarcodeScannerOptions
import com.google.mlkit.vision.barcode.BarcodeScanning
import com.google.mlkit.vision.barcode.common.Barcode
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.webrtc.VideoFrame
import org.webrtc.VideoSink
import org.webrtc.VideoTrack
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

/** One-shot sink on the identified SCREEN track. No disk or additional projection. */
internal class ScreenReader(private val activity: MainActivity, private val engine: FlutterEngine) {
    private val handler = Handler(Looper.getMainLooper())
    private val work = Executors.newSingleThreadExecutor()
    private val channel = MethodChannel(engine.dartExecutor.binaryMessenger, "mmr/screen_reader")
    private var cancel: (() -> Unit)? = null
    private var serial = 0L

    init { channel.setMethodCallHandler(::handle) }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "close" -> { invalidate(); result.success(null) }
                "freeze" -> freeze(call, result)
                "recognize" -> recognize(call, result)
                "open" -> {
                    val raw = requireNotNull(call.arguments as? String)
                    val uri = Uri.parse(raw)
                    require(uri.scheme in setOf("http", "https") && !uri.host.isNullOrBlank()
                        && uri.userInfo == null && raw.none { it.isWhitespace() || it.isISOControl() || it == '\\' })
                    activity.startActivity(Intent(Intent.ACTION_VIEW, uri).addCategory(Intent.CATEGORY_BROWSABLE))
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        } catch (_: Exception) { result.error("UNAVAILABLE", null, null) }
    }

    private fun invalidate() {
        serial++
        cancel?.invoke()
        cancel = null
    }

    private fun freeze(call: MethodCall, result: MethodChannel.Result) {
        invalidate()
        val request = serial
        val plugin = engine.plugins.get(FlutterWebRTCPlugin::class.java) as FlutterWebRTCPlugin
        val peer = call.argument<String>("peer")?.ifEmpty { null }
        val track = plugin.getTrackForId(requireNotNull(call.argument<String>("id")), peer) as? VideoTrack
        require(track != null && !track.isDisposed && track.enabled())
        val claimed = AtomicBoolean()
        lateinit var sink: VideoSink
        fun detach() {
            runCatching { if (!track.isDisposed) track.removeSink(sink) }
        }
        sink = VideoSink { frame ->
            if (!claimed.compareAndSet(false, true)) return@VideoSink
            frame.retain()
            handler.post {
                detach()
                if (request != serial) { frame.release(); return@post }
                cancel = null
                work.execute {
                    val bytes = try { encode(frame) } catch (_: Exception) { null } finally { frame.release() }
                    handler.post {
                        if (bytes != null && request == serial) result.success(bytes)
                        else result.error("FRAME", null, null)
                    }
                }
            }
        }
        track.addSink(sink)
        cancel = {
            claimed.set(true)
            detach()
            result.error("CANCELLED", null, null)
        }
        handler.postDelayed({
            if (serial == request && claimed.compareAndSet(false, true)) {
                cancel = null
                detach()
                result.error("NO_FRAME", null, null)
            }
        }, 3000)
    }

    private fun encode(frame: VideoFrame): ByteArray {
        val yuv = requireNotNull(frame.buffer.toI420())
        val w = yuv.width and -2
        val h = yuv.height and -2
        val data: ByteArray
        try {
            require(w > 0 && h > 0 && w.toLong() * h <= 9000000)
            data = ByteArray(w*h*3/2)
            val y = yuv.dataY.duplicate()
            for (row in 0 until h) {
                y.position(row*yuv.strideY)
                y.get(data, row*w, w)
            }
            val u = yuv.dataU
            val v = yuv.dataV
            var at = w*h
            for (row in 0 until h/2) for (col in 0 until w/2) {
                data[at++] = v.get(row*yuv.strideV+col)
                data[at++] = u.get(row*yuv.strideU+col)
            }
        } finally { yuv.release() }
        val out = ByteArrayOutputStream()
        check(YuvImage(data, ImageFormat.NV21, w, h, null).compressToJpeg(Rect(0,0,w,h), 95, out))
        val bytes = out.toByteArray()
        if (frame.rotation == 0) return bytes
        val raw = BitmapFactory.decodeByteArray(bytes,0,bytes.size)
        val rotated = Bitmap.createBitmap(raw,0,0,w,h, Matrix().apply { postRotate(frame.rotation.toFloat()) },true)
        raw.recycle()
        out.reset()
        rotated.compress(Bitmap.CompressFormat.JPEG, 95, out)
        rotated.recycle()
        return out.toByteArray()
    }

    private fun recognize(call: MethodCall, result: MethodChannel.Result) {
        val request = serial
        val bytes = requireNotNull(call.argument<ByteArray>("bytes"))
        val qr = call.argument<Boolean>("qr") == true
        val crop = call.argument<List<Double>>("crop")
        work.execute {
            val bitmap = runCatching {
                val raw = requireNotNull(BitmapFactory.decodeByteArray(bytes,0,bytes.size))
                if (crop == null) raw else {
                    val x = (crop[0]*raw.width).toInt()
                    val y = (crop[1]*raw.height).toInt()
                    val sub = Bitmap.createBitmap(raw,x,y,
                        ((crop[2]*raw.width).toInt()-x).coerceAtLeast(1),
                        ((crop[3]*raw.height).toInt()-y).coerceAtLeast(1))
                    if (raw !== sub) raw.recycle()
                    sub
                }
            }.getOrNull()
            handler.post {
                if (bitmap == null || request != serial) {
                    bitmap?.recycle()
                    result.error("CANCELLED", null, null)
                    return@post
                }
                fun finish(data: Any?) {
                    bitmap.recycle()
                    if (request != serial || data == null) result.error("READ", null, null)
                    else result.success(data)
                }
                fun box(r: Rect?) = r?.let {
                    listOf(it.left.toDouble()/bitmap.width, it.top.toDouble()/bitmap.height,
                        it.right.toDouble()/bitmap.width, it.bottom.toDouble()/bitmap.height)
                }
                try {
                    val image = InputImage.fromBitmap(bitmap,0)
                    if (qr) {
                        val scanner = BarcodeScanning.getClient(BarcodeScannerOptions.Builder()
                            .setBarcodeFormats(Barcode.FORMAT_QR_CODE).build())
                        scanner.process(image).addOnCompleteListener { task ->
                            scanner.close()
                            finish(if (task.isSuccessful) task.result.mapNotNull { code ->
                                code.rawValue?.let { mapOf("value" to it, "box" to box(code.boundingBox)) }
                            } else null)
                        }
                    } else {
                        val reader = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
                        reader.process(image).addOnCompleteListener { task ->
                            reader.close()
                            finish(if (task.isSuccessful) task.result.textBlocks.flatMap { block ->
                                block.lines.map { line -> mapOf("value" to line.text, "box" to box(line.boundingBox),
                                    "words" to line.elements.map { mapOf("value" to it.text,"box" to box(it.boundingBox)) }) }
                            } else null)
                        }
                    }
                } catch (_: Exception) { finish(null) }
            }
        }
    }

    fun dispose() {
        invalidate()
        channel.setMethodCallHandler(null)
        work.shutdown()
    }
}
