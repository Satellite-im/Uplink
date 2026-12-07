package com.infamousvague.ghostmessaging

/**
 * A business that writes by RCS (a carrier's notices, a shop's receipts: Google Messages' business chats) has no
 * phone number. Google Messages knows it by its agent's id ("acme_bank_4x7k2m9q_agent@rbm.goog"): its on-phone
 * connection says that id where a person's number would be (GmWeb), and it keeps the conversation in Android's
 * database under a stand-in address, the same id in base32 at bot.rcs.google.com. One sender written two ways, and
 * nobody's contact under either: Uplink asked Android for the conversation of the first writing, was given none, and
 * kept the chat in a thread of its own beside Android's; and each of the two was called by the writing it was found
 * under, an id and a code, never by the business's name (seen on a paired Mac, 2026-12-07: one notice standing as two
 * conversations, one named by the id and one by its base32).
 *
 * What is the same business, what it is called, and which of the bridge's conversations are its own are said here,
 * with nothing of Android's in them, so the phone's unit tests can hold them (RcsBusinessTest).
 */
object RcsBusiness {
    /** Where Google Messages keeps a business in Android's database: its id in base32, at this. (A group's is at rcs.google.com.) */
    private const val STAND_IN = "@bot.rcs.google.com"

    /** Whether [address] is the stand-in Android's database has for a business. */
    fun isStandIn(address: String): Boolean = address.trim().endsWith(STAND_IN, ignoreCase = true)

    /**
     * The agent's id behind [address]: the address itself as Google Messages' connection gives it (an id at one of
     * Google's own names, rbm.goog), or what its stand-in in Android's database says in base32. Null for anything
     * else (a number, an email address, a sender's name, a group's stand-in), and for a stand-in that cannot be read.
     */
    fun id(address: String): String? {
        val a = address.trim()
        if (isStandIn(a)) return decode(a.dropLast(STAND_IN.length))?.split('\u001f')?.firstOrNull { it.isNotBlank() }?.trim()
        val at = a.lastIndexOf('@')
        if (at <= 0) return null
        val host = a.substring(at + 1).lowercase()
        return if (host == "goog" || host.endsWith(".goog")) a else null
    }

    /**
     * What both writings of one business share, and no two businesses do: its id without Google's name after it, in
     * lower case. Null for what is not a business. A stand-in that is not base32 after all is still a business, known
     * by its code.
     */
    fun key(address: String): String? {
        val a = address.trim()
        id(a)?.let { return it.substringBefore('@').trim().lowercase().ifEmpty { null } }
        return if (isStandIn(a)) a.dropLast(STAND_IN.length).lowercase().ifEmpty { null } else null
    }

    /** The business a conversation is with, by its [key]: one to one, and its one other person a business. */
    fun of(group: Boolean, addresses: List<String>): String? = if (group) null else addresses.singleOrNull()?.let { key(it) }

    /**
     * What a business is called where Google Messages has not said: its id without Google's name after it, which at
     * least says whose it is. Never the code; null where the code cannot be read.
     */
    fun plainName(address: String): String? = id(address)?.substringBefore('@')?.trim()?.ifEmpty { null }

    /** Whether [title] is a name someone gave, and not one more writing of the business's id. */
    fun isName(title: String?, address: String?): Boolean {
        val t = title?.trim().orEmpty()
        if (t.isEmpty() || key(t) != null) return false
        if (address == null) return true
        return !t.equals(address.trim(), ignoreCase = true) && t.lowercase() != key(address)
    }

    /** A conversation as the bridge keeps it, for the rules below. */
    data class Kept(val title: String?, val group: Boolean, val addresses: List<String>)

    /**
     * What Google Messages calls each business the bridge keeps a conversation with, by [key]: the name of its
     * conversation there. [kept] oldest first, so the newest name stands where one has changed.
     */
    fun names(kept: List<Kept>): Map<String, String> {
        val out = HashMap<String, String>()
        for (c in kept) {
            val k = of(c.group, c.addresses) ?: continue
            if (isName(c.title, c.addresses.single())) out[k] = c.title!!.trim()
        }
        return out
    }

    /**
     * Whether a conversation the bridge keeps ([c]) is the business [key]'s, called [name] by Google Messages: its one
     * person is that business under either writing; or it names nobody (a notification of a business says who wrote,
     * not from where) and goes by the business's own name.
     */
    fun isOf(key: String, name: String?, c: Kept): Boolean {
        if (c.group) return false
        if (c.addresses.isEmpty()) return isName(name, null) && c.title?.trim() == name!!.trim()
        return c.addresses.size == 1 && key(c.addresses[0]) == key
    }

    /** The address Android's database has for the business [key], among every address it keeps ([all]); null where none. */
    fun standInAmong(key: String, all: Iterable<String>): String? = all.firstOrNull { isStandIn(it) && key(it) == key }

    /**
     * A set of conversations Uplink keeps by thread (the archived, the pinned, the muted) once the bridge's own
     * threads [from] have become [to]. They leave it, being no conversation any more. [to] takes their place in it
     * only where it is [fresh], a thread nothing was in before: a conversation Android already has keeps what was
     * chosen for it. In the archive ([every]) only where all of them were: one of them still on the list was still
     * being looked at there.
     */
    fun joinedFlags(set: Set<Long>, from: Set<Long>, to: Long, fresh: Boolean, every: Boolean): Set<Long> {
        if (from.isEmpty()) return set
        val carried = fresh && (if (every) from.all { it in set } else from.any { it in set })
        return (set - from) + (if (carried) setOf(to) else emptySet())
    }

    /** Base32 (RFC 4648, either case, padded or not) as text; null for what is not base32, or not text. */
    private fun decode(code: String): String? {
        val alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567"
        val bytes = java.io.ByteArrayOutputStream()
        var buffer = 0
        var bits = 0
        for (ch in code.trim().trimEnd('=').uppercase()) {
            val v = alphabet.indexOf(ch)
            if (v < 0) return null
            buffer = ((buffer shl 5) or v) and 0xfff
            bits += 5
            if (bits >= 8) { bits -= 8; bytes.write((buffer shr bits) and 0xff) }
        }
        val text = try { bytes.toString("UTF-8") } catch (_: Exception) { return null }
        return text.takeIf { it.isNotBlank() && it.none { c -> c == '�' || (c.isISOControl() && c != '\u001f') } }
    }
}
