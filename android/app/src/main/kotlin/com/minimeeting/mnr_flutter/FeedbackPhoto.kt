package com.minimeeting.mnr_flutter

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import java.io.ByteArrayOutputStream

/** Re-encoding also strips photo metadata. 60,000 bytes become 80,000 Base64 characters. */
internal fun feedbackImage(bytes: ByteArray): ByteArray? {
    val info = BitmapFactory.Options().apply { inJustDecodeBounds = true }
    BitmapFactory.decodeByteArray(bytes, 0, bytes.size, info)
    require(info.outMimeType in setOf("image/jpeg", "image/png"))
    var bitmap = requireNotNull(BitmapFactory.decodeByteArray(bytes, 0, bytes.size,
        BitmapFactory.Options().apply {
            inSampleSize = 1
            val extent = maxOf(info.outWidth, info.outHeight)
            require(extent > 0)
            while (extent > 1600L * inSampleSize) inSampleSize *= 2
        }))
    try {
        val output = ByteArrayOutputStream()
        while (true) {
            for (quality in listOf(88, 72, 54)) {
                output.reset()
                if (bitmap.compress(Bitmap.CompressFormat.JPEG, quality, output) && output.size() <= 60000)
                    return output.toByteArray()
            }
            if (maxOf(bitmap.width, bitmap.height) <= 240) return null
            val smaller = Bitmap.createScaledBitmap(bitmap, maxOf(1, bitmap.width * 3/4),
                maxOf(1, bitmap.height * 3/4), true)
            bitmap.recycle()
            bitmap = smaller
        }
    } finally { bitmap.recycle() }
}
