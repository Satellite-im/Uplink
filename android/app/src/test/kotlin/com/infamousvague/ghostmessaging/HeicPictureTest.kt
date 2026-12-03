package com.infamousvague.ghostmessaging

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** GMFB-87: which pictures the phone makes a JPEG for a computer that reads no HEIC, and what it leaves alone. */
class HeicPictureTest {
    private fun box(brand: String) = byteArrayOf(0, 0, 0, 24) + "ftyp$brand".toByteArray(Charsets.US_ASCII) + ByteArray(12)

    @Test
    fun aHeifFileIsKnownByItsBrand() {
        for (brand in listOf("heic", "heix", "mif1", "msf1", "hevc")) assertTrue(brand, HeicPicture.isHeif(box(brand)))
    }

    @Test
    fun otherFilesAreNot() {
        assertFalse("an MP4", HeicPicture.isHeif(box("isom")))
        assertFalse(HeicPicture.isHeif(byteArrayOf(0xFF.toByte(), 0xD8.toByte(), 0xFF.toByte(), 0xE0.toByte(), 0, 0, 0, 0, 0, 0, 0, 0)))
        assertFalse(HeicPicture.isHeif(ByteArray(4)))
    }

    @Test
    fun whatIsNotAHeifComesBackAsItWas() {
        val jpeg = byteArrayOf(0xFF.toByte(), 0xD8.toByte(), 0xFF.toByte(), 0xE0.toByte(), 1, 2, 3, 4, 5, 6, 7, 8)
        assertArrayEquals(jpeg, HeicPicture.asJpeg(jpeg))
    }
}
