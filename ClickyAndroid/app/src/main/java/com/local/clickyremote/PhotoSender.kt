package com.local.clickyremote

import android.content.Context
import android.graphics.Bitmap
import android.graphics.ImageDecoder
import android.net.Uri
import androidx.core.content.FileProvider
import java.io.ByteArrayOutputStream
import java.io.File

object PhotoSender {
    /**
     * Loads the picture, shrinks it to at most maxSide pixels on its longest side, and returns it as JPEG
     * (quality 85), the same as the iPhone remote. Returns null if the picture cannot be read.
     */
    fun jpegForSending(context: Context, uri: Uri, maxSide: Int = 1600): ByteArray? {
        return try {
            val source = ImageDecoder.createSource(context.contentResolver, uri)
            val bitmap = ImageDecoder.decodeBitmap(source) { decoder, info, _ ->
                val (w, h) = scaledSize(info.size.width, info.size.height, maxSide)
                decoder.setTargetSize(w, h)
                decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
            }
            val out = ByteArrayOutputStream()
            bitmap.compress(Bitmap.CompressFormat.JPEG, 85, out)
            bitmap.recycle()
            out.toByteArray()
        } catch (e: Exception) {
            null
        } catch (e: OutOfMemoryError) {
            null
        }
    }

    /** A fresh place for the camera app to write its picture. */
    fun newCameraUri(context: Context): Uri {
        val dir = File(context.cacheDir, "camera")
        dir.mkdirs()
        val file = File(dir, "shot.jpg")
        if (file.exists()) file.delete()
        return FileProvider.getUriForFile(context, context.packageName + ".fileprovider", file)
    }
}
