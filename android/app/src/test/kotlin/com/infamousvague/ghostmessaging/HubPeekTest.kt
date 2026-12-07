package com.infamousvague.ghostmessaging

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test
import java.io.DataInputStream
import java.io.OutputStream
import java.net.ServerSocket
import java.security.MessageDigest
import java.security.Signature
import java.util.Base64

/**
 * The fifteen-minute look at the hub (HubPeek.kt): against a hub written out here, and, where GHOST_TEST_HUB names
 * one (`dart run relay/bin/relay.dart --port 18999`, then GHOST_TEST_HUB=ws://127.0.0.1:18999/hub), the real one.
 */
class HubPeekTest {
    private fun serverFrame(out: OutputStream, text: String) {
        val payload = text.toByteArray()
        out.write(0x81)
        out.write(payload.size)
        out.write(payload)
        out.flush()
    }

    private fun clientText(input: DataInputStream): String {
        input.readUnsignedByte()
        val b1 = input.readUnsignedByte()
        var length = (b1 and 0x7F).toLong()
        if (length == 126L) length = input.readUnsignedShort().toLong()
        val mask = ByteArray(4).also { input.readFully(it) }
        val payload = ByteArray(length.toInt()).also { input.readFully(it) }
        for (i in payload.indices) payload[i] = (payload[i].toInt() xor mask[i % 4].toInt()).toByte()
        return String(payload)
    }

    /** A hub that greets with [hello] and answers a sign-in with [answer]; what the client said, in [said]. */
    private fun hub(hello: String, answer: String, said: MutableList<String>): Pair<String, Thread> {
        val server = ServerSocket(0)
        val t = Thread {
            server.use { srv ->
                srv.accept().use { s ->
                    val input = DataInputStream(s.getInputStream().buffered())
                    val out = s.getOutputStream()
                    val head = StringBuilder()
                    while (!head.endsWith("\r\n\r\n")) head.append(input.read().toChar())
                    val key = head.lines().first { it.startsWith("Sec-WebSocket-Key:") }.substringAfter(':').trim()
                    val accept = Base64.getEncoder().encodeToString(MessageDigest.getInstance("SHA-1").digest((key + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11").toByteArray()))
                    out.write("HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: $accept\r\n\r\n".toByteArray())
                    out.flush()
                    serverFrame(out, hello)
                    try {
                        val first = clientText(input)
                        said += first
                        if (!first.startsWith("{")) return@use
                        serverFrame(out, answer)
                        clientText(input)
                    } catch (_: Exception) {}
                }
            }
        }.apply { start() }
        return "ws://127.0.0.1:${server.localPort}/hub" to t
    }

    @Test
    fun itSignsInOnlyToLookAndReadsHowMuchIsHeld() {
        val said = mutableListOf<String>()
        val (url, t) = hub("{\"hello\":\"0a0b\",\"peek\":true}", "{\"ok\":true,\"held\":3,\"peek\":true,\"here\":false}", said)
        var signed: ByteArray? = null
        val held = HubPeek.look(url, "ab".repeat(16), ByteArray(33) { 2 }, { signed = it; ByteArray(64) }, waitSeconds = 5)
        t.join(3000)
        assertEquals(3, held)
        assertTrue("the greeting and the hub's number are what is signed", signed!!.contentEquals("ghost-hub v1 ".toByteArray() + byteArrayOf(10, 11)))
        val hello = JSONObject(said[0])
        assertEquals(true, hello.getBoolean("peek"))
        assertEquals("ab".repeat(16), hello.getString("id"))
    }

    // GMFB-119: the hub says whether a computer of the account is signed in, and the look says so.
    @Test
    fun itReadsWhetherAnotherDeviceIsHere() {
        val said = mutableListOf<String>()
        val (url, t) = hub("{\"hello\":\"0a0b\",\"peek\":true}", "{\"ok\":true,\"held\":2,\"peek\":true,\"here\":true}", said)
        val looked = HubPeek.lookHere(url, "ab".repeat(16), ByteArray(33) { 2 }, { ByteArray(64) }, waitSeconds = 5)
        t.join(3000)
        assertEquals(Pair(2, true), looked)
    }

    @Test
    fun aHubThatTakesV2IsSignedV2BoundToTheHostDialled() {
        val said = mutableListOf<String>()
        val (url, t) = hub("{\"hello\":\"0a0b\",\"peek\":true,\"v2\":true}", "{\"ok\":true,\"held\":1,\"peek\":true,\"here\":false}", said)
        var signed: ByteArray? = null
        val held = HubPeek.look(url, "ab".repeat(16), ByteArray(33) { 2 }, { signed = it; ByteArray(64) }, waitSeconds = 5)
        t.join(3000)
        assertEquals(1, held)
        val host = "127.0.0.1:" + url.substringAfter("127.0.0.1:").substringBefore("/")
        assertEquals(host, HubPeek.hostOf(url))
        assertTrue("the v2 words, the host dialled and the hub's number are what is signed",
            signed!!.contentEquals("ghost-hub v2 ".toByteArray() + byteArrayOf(host.length.toByte()) + host.toByteArray() + byteArrayOf(10, 11)))
        val hello = JSONObject(said[0])
        assertEquals(2, hello.getInt("v"))
        assertEquals(host, hello.getString("host"))
        // The host as lib/net/hub_carrier.dart writes it: lower case, the scheme's own port left out.
        assertEquals("gogho.st", HubPeek.hostOf("wss://GoGho.st:443/hub"))
        assertEquals("relay.example.com:8443", HubPeek.hostOf("wss://relay.example.com:8443/hub"))
        assertEquals("[::1]:8787", HubPeek.hostOf("ws://[::1]:8787/hub"))
    }

    @Test
    fun aHubThatDoesNotSayItKnowsALookIsNotSignedInTo() {
        val said = mutableListOf<String>()
        val (url, t) = hub("{\"hello\":\"0a0b\"}", "{\"ok\":true,\"held\":3}", said)
        var signedAnything = false
        val held = HubPeek.look(url, "ab".repeat(16), ByteArray(33), { signedAnything = true; ByteArray(64) }, waitSeconds = 3)
        t.join(3000)
        assertNull(held)
        assertTrue(!signedAnything)
        assertTrue("nothing signed in with: ${said}", said.none { it.startsWith("{") })
    }

    @Test
    fun anAnswerThatIsNoLookIsNotBelieved() {
        val said = mutableListOf<String>()
        val (url, t) = hub("{\"hello\":\"0a0b\",\"peek\":true}", "{\"ok\":true,\"held\":3}", said)
        val held = HubPeek.look(url, "ab".repeat(16), ByteArray(33), { ByteArray(64) }, waitSeconds = 3)
        t.join(3000)
        assertNull(held)
    }

    // Matt, 2026-12-07: "I don't see stuff like "new message from tintin" with a message preview or anything". The look
    // has the app take what is held and say it by name; these are how it knows the app has.
    @Test
    fun theAppHasTakenThemOnceNothingIsHeldOrItIsSignedIn() {
        val waits = mutableListOf<Long>()
        // Still held, then a look that could not be made, then nothing held.
        val looks = ArrayDeque(listOf<Pair<Int, Boolean>?>(Pair(2, false), null, Pair(0, false)))
        assertTrue(HubPeek.taken({ looks.removeFirst() }, tries = 5, every = 3000, pause = { waits += it }))
        assertEquals("a wait before each look, and no look after the one that found nothing", listOf(3000L, 3000L, 3000L), waits)
        assertTrue("the account signed in is the app itself", HubPeek.taken({ Pair(2, true) }, tries = 1, pause = {}))
    }

    @Test
    fun aNotificationPutUpSaysTheAppHasThemWhateverALookSays() {
        var looked = 0
        var said = false
        // The app on another relay than the look's: still held there, and said all the same.
        assertTrue(HubPeek.taken({ looked++; said = true; Pair(1, false) }, said = { said }, tries = 5, pause = {}))
        assertEquals("looked once, then heard of the notification before looking again", 1, looked)
    }

    @Test
    fun anAppThatNeverTakesThemIsGivenUpOn() {
        var looked = 0
        assertFalse(HubPeek.taken({ looked++; Pair(1, false) }, tries = 4, pause = {}))
        assertEquals(4, looked)
        assertFalse("nor one whose relay can't be asked", HubPeek.taken({ null }, tries = 3, pause = {}))
    }

    @Test
    fun theLookWaitsWhileTheAppIsStillSayingWhatItTook() {
        // A clock that moves only as the wait pauses.
        var clock = 100_000L
        val pauses = { ms: Long -> clock += ms }
        // Nothing said: the least, and no more.
        HubPeek.settle(lastSaid = { 0L }, now = { clock }, least = 5000, quiet = 3000, most = 20000, pause = pauses)
        assertEquals(105_000L, clock)
        // Said four seconds in and again at six: until three quiet seconds after the last.
        clock = 200_000L
        HubPeek.settle(lastSaid = { if (clock >= 206_000L) 206_000L else if (clock >= 204_000L) 204_000L else 0L }, now = { clock }, least = 5000, quiet = 3000, most = 20000, pause = pauses)
        assertEquals(209_000L, clock)
        // Never quiet: the most, and then the job is given back to Android.
        clock = 300_000L
        HubPeek.settle(lastSaid = { clock }, now = { clock }, least = 5000, quiet = 3000, most = 20000, pause = pauses)
        assertEquals(320_000L, clock)
    }

    @Test
    fun againstTheRealHub() {
        val url = System.getenv("GHOST_TEST_HUB")
        assumeTrue(url != null)
        val pair = E2eCrypto.newKeyPair()
        val pub = E2eCrypto.publicBytes(pair.public)
        val sign = { m: ByteArray -> Net.rawSignature(Signature.getInstance("SHA256withECDSA").apply { initSign(pair.private); update(m) }.sign())!! }
        assertEquals(0, HubPeek.look(url!!, Net.idOf(pub), pub, sign, waitSeconds = 5))
    }
}
