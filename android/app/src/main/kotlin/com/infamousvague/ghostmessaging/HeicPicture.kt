package com.infamousvague.ghostmessaging

import android.graphics.Bitmap
import android.graphics.ImageDecoder
import java.io.ByteArrayOutputStream
import java.nio.ByteBuffer

/**
 * A HEIC or HEIF picture made a JPEG, for a computer that can't read one (GMFB-87, Windows 0.12.97: "when users of
 * iphones send images over sms they frequently use high efficiency image container file types and they do not render
 * in uplink"). Windows and Linux have no HEIC reader of their own; the phone has (ImageDecoder, Android 9 and later),
 * so it reads the picture, turned as it was taken, and hands the computer a JPEG in its place.
 */
object HeicPicture {
    /** The brands a HEIF file names in its `ftyp` box: a still picture or a run of them, HEVC or AV1 within. */
    private val brands = setOf("heic", "heix", "hevc", "hevx", "heim", "heis", "hevm", "hevs", "mif1", "msf1", "avif")

    /** Whether [bytes] are a HEIF file: `ftyp` four bytes in, and a HEIF brand after it. */
    fun isHeif(bytes: ByteArray): Boolean {
        if (bytes.size < 12) return false
        if (String(bytes, 4, 4, Charsets.US_ASCII) != "ftyp") return false
        return String(bytes, 8, 4, Charsets.US_ASCII) in brands
    }

    /** [bytes] as a JPEG where they are a HEIF picture the phone can read; as they are otherwise. */
    fun asJpeg(bytes: ByteArray): ByteArray {
        if (!isHeif(bytes)) return bytes
        return try {
            val bitmap = ImageDecoder.decodeBitmap(ImageDecoder.createSource(ByteBuffer.wrap(bytes))) { decoder, _, _ ->
                // Drawn in memory, so it can be written out as a JPEG.
                decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
            }
            val out = ByteArrayOutputStream(bytes.size)
            bitmap.compress(Bitmap.CompressFormat.JPEG, 90, out)
            bitmap.recycle()
            out.toByteArray()
        } catch (_: Exception) {
            bytes
        }
    }
}
