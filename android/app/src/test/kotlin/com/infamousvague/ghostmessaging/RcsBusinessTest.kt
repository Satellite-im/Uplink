package com.infamousvague.ghostmessaging

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * A business that writes by RCS is one conversation, called by the business's name ([RcsBusiness]). Google Messages'
 * on-phone connection gives its agent's id where a person's number would be, and Android's database keeps it under
 * that id in base32: the chat stood twice in the list, once under each, named by the id and by the code.
 *
 * The ids here are made up; the stand-ins are their base32 as any encoder gives it.
 */
class RcsBusinessTest {
    private val id = "acme_bank_4x7k2m9q_agent@rbm.goog"
    private val standIn = "mfrw2zk7mjqw4227gr4do2zsnu4xcx3bm5sw45caojrg2lthn5xwo@bot.rcs.google.com"
    private val other = "corner_cafe_p3n8d2ka_agent@rbm.goog"
    private val otherStandIn = "mnxxe3tfojpwgylgmvpxam3ohbsde23bl5qwozlooraheytnfztw633h@bot.rcs.google.com"

    private fun kept(title: String?, vararg addresses: String, group: Boolean = false) = RcsBusiness.Kept(title, group, addresses.toList())

    // --- one business, however it is written ---------------------------------------------------------------------

    @Test
    fun theIdAndItsStandInAreOneBusiness() {
        assertEquals("acme_bank_4x7k2m9q_agent", RcsBusiness.key(id))
        assertEquals(RcsBusiness.key(id), RcsBusiness.key(standIn))
    }

    @Test
    fun aStandInSaysTheIdItStandsFor() {
        assertEquals(id, RcsBusiness.id(standIn))
        assertEquals(id, RcsBusiness.id(id))
    }

    @Test
    fun aStandInIsReadPaddedOrNotAndInEitherCase() {
        assertEquals(RcsBusiness.key(id), RcsBusiness.key(standIn.replace("@", "===@")))
        assertEquals(RcsBusiness.key(id), RcsBusiness.key(standIn.uppercase()))
        assertEquals(RcsBusiness.key(id), RcsBusiness.key("  $standIn "))
    }

    @Test
    fun aStandInOfTheIdWithoutGooglesNameIsTheSameBusiness() {
        // Whether or not the id is written whole in the stand-in, it is the one business.
        assertEquals(RcsBusiness.key(id), RcsBusiness.key("mfrw2zk7mjqw4227gr4do2zsnu4xcx3bm5sw45a@bot.rcs.google.com"))
    }

    @Test
    fun twoBusinessesAreTwo() {
        assertNotEquals(RcsBusiness.key(id), RcsBusiness.key(other))
        assertNotEquals(RcsBusiness.key(standIn), RcsBusiness.key(otherStandIn))
        assertEquals(RcsBusiness.key(other), RcsBusiness.key(otherStandIn))
    }

    @Test
    fun whatIsNoBusinessHasNoKey() {
        assertNull(RcsBusiness.key("+1 (555) 123-0001"))
        assertNull(RcsBusiness.key("28849"))
        assertNull(RcsBusiness.key("AMAZON"))
        assertNull(RcsBusiness.key("maya@example.com"))
        assertNull(RcsBusiness.key(""))
        // An RCS group's stand-in is a group's (Store.isRcsStandIn), not a business's.
        assertNull(RcsBusiness.key("ijxw62zamnwhkyq7fmytknjvgaytama7mfrggmjsgm@rcs.google.com"))
        assertFalse(RcsBusiness.isStandIn("ijxw62zamnwhkyq7fmytknjvgaytama7mfrggmjsgm@rcs.google.com"))
    }

    @Test
    fun aStandInThatCannotBeReadIsStillABusiness() {
        // Not base32 (it has an 8 and a 1): no id to read, but nobody's number either, and never another business.
        val odd = "a1b8@bot.rcs.google.com"
        assertTrue(RcsBusiness.isStandIn(odd))
        assertNull(RcsBusiness.id(odd))
        assertEquals("a1b8", RcsBusiness.key(odd))
        assertNull(RcsBusiness.plainName(odd))
    }

    @Test
    fun aConversationIsABusinessesWhereItsOnePersonIsOne() {
        assertEquals(RcsBusiness.key(id), RcsBusiness.of(false, listOf(id)))
        assertEquals(RcsBusiness.key(id), RcsBusiness.of(false, listOf(standIn)))
        assertNull(RcsBusiness.of(true, listOf(id)))
        assertNull(RcsBusiness.of(false, listOf(id, "+15551230001")))
        assertNull(RcsBusiness.of(false, emptyList()))
        assertNull(RcsBusiness.of(false, listOf("+15551230001")))
    }

    // --- what it is called -------------------------------------------------------------------------------------------

    @Test
    fun aBusinessIsCalledWhatGoogleMessagesCallsIt() {
        val names = RcsBusiness.names(listOf(kept("Acme Bank", id), kept("Corner Cafe", otherStandIn)))
        assertEquals("Acme Bank", names[RcsBusiness.key(standIn)])
        assertEquals("Corner Cafe", names[RcsBusiness.key(other)])
    }

    @Test
    fun theNewestNameStands() {
        // Oldest first: the business has changed what it is called.
        assertEquals("Acme Bank Alerts", RcsBusiness.names(listOf(kept("Acme Bank", id), kept("Acme Bank Alerts", standIn)))[RcsBusiness.key(id)])
    }

    @Test
    fun anIdIsNoName() {
        // Google Messages had no name for it and gave the id again: the name is still not known.
        assertTrue(RcsBusiness.names(listOf(kept(id, id), kept(null, id), kept("  ", id), kept("acme_bank_4x7k2m9q_agent", id), kept(standIn, id))).isEmpty())
        assertFalse(RcsBusiness.isName(id, null))
        assertTrue(RcsBusiness.isName("Acme Bank", id))
    }

    @Test
    fun onlyABusinessesOwnConversationNamesIt() {
        // A group it is in, a person, and a conversation that names nobody say nothing of what a business is called.
        assertTrue(RcsBusiness.names(listOf(kept("Offers", id, "+15551230001", group = true), kept("Maya", "+15551230001"), kept("Acme Bank"))).isEmpty())
    }

    @Test
    fun withNoNameItGoesByItsIdMadeReadableNeverTheCode() {
        assertEquals("acme_bank_4x7k2m9q_agent", RcsBusiness.plainName(standIn))
        assertEquals("acme_bank_4x7k2m9q_agent", RcsBusiness.plainName(id))
        assertNull(RcsBusiness.plainName("+15551230001"))
    }

    // --- one conversation --------------------------------------------------------------------------------------------

    @Test
    fun androidsAddressForABusinessIsFoundAmongAllItKeeps() {
        val all = listOf("+15551230001", "28849", otherStandIn, "ijxw62zamnwhkyq7fmytknjvgaytama7mfrggmjsgm@rcs.google.com", standIn)
        assertEquals(standIn, RcsBusiness.standInAmong(RcsBusiness.key(id)!!, all))
        assertEquals(otherStandIn, RcsBusiness.standInAmong(RcsBusiness.key(other)!!, all))
        assertNull(RcsBusiness.standInAmong(RcsBusiness.key(id)!!, listOf("+15551230001", otherStandIn)))
        // The id itself is not where Android keeps it: only the stand-in is.
        assertNull(RcsBusiness.standInAmong(RcsBusiness.key(id)!!, listOf(id)))
    }

    @Test
    fun oneThreadForABusinessWhicheverConversationToldOfIt() {
        // Where Android has no thread for it, the bridge's is named by the business: the same from the on-phone
        // connection's conversation and from a notification's, which Google Messages numbers differently.
        val key = RcsBusiness.key(id)!!
        assertEquals(GmBridge.syntheticThread("business:$key"), GmBridge.syntheticThread("business:${RcsBusiness.key(standIn)}"))
        assertNotEquals(GmBridge.syntheticThread("business:$key"), GmBridge.syntheticThread("business:${RcsBusiness.key(other)}"))
        assertTrue(GmBridge.syntheticThread("business:$key") < 0)
    }

    @Test
    fun itsOtherConversationsAreItsOwn() {
        val key = RcsBusiness.key(id)!!
        // Kept under its other writing.
        assertTrue(RcsBusiness.isOf(key, "Acme Bank", kept("Acme Bank", standIn)))
        assertTrue(RcsBusiness.isOf(key, null, kept(null, id)))
        // What a notification of it was kept as: nobody named, called by the business's name.
        assertTrue(RcsBusiness.isOf(key, "Acme Bank", kept("Acme Bank")))
        assertTrue(RcsBusiness.isOf(key, " Acme Bank ", kept("Acme Bank")))
    }

    @Test
    fun anotherConversationIsNotItsOwn() {
        val key = RcsBusiness.key(id)!!
        assertFalse(RcsBusiness.isOf(key, "Acme Bank", kept("Corner Cafe", other)))
        assertFalse(RcsBusiness.isOf(key, "Acme Bank", kept("Corner Cafe")))
        assertFalse(RcsBusiness.isOf(key, "Acme Bank", kept("Acme Bank", "+15551230001")))
        assertFalse(RcsBusiness.isOf(key, "Acme Bank", kept("Acme Bank", id, "+15551230001", group = true)))
        assertFalse(RcsBusiness.isOf(key, "Acme Bank", kept("Acme Bank", group = true)))
        // With no name known, or only its id for one, a conversation that names nobody cannot be told to be its own.
        assertFalse(RcsBusiness.isOf(key, null, kept(null)))
        assertFalse(RcsBusiness.isOf(key, "", kept("")))
        assertFalse(RcsBusiness.isOf(key, id, kept(id)))
    }

    // --- what was chosen for the conversations that become one -----------------------------------------------------

    private val a = -101L
    private val b = -202L
    private val joined = -303L

    @Test
    fun twoArchivedThatBecomeANewOneStayArchived() {
        assertEquals(setOf(7L, joined), RcsBusiness.joinedFlags(setOf(7L, a, b), setOf(a, b), joined, fresh = true, every = true))
    }

    @Test
    fun oneStillOnTheListKeepsTheNewOneThere() {
        assertEquals(setOf(7L), RcsBusiness.joinedFlags(setOf(7L, a), setOf(a, b), joined, fresh = true, every = true))
    }

    @Test
    fun aPinOrAMuteOnEitherGoesWithIt() {
        assertEquals(setOf(joined), RcsBusiness.joinedFlags(setOf(a), setOf(a, b), joined, fresh = true, every = false))
        assertEquals(emptySet<Long>(), RcsBusiness.joinedFlags(emptySet(), setOf(a, b), joined, fresh = true, every = false))
    }

    @Test
    fun aConversationAndroidAlreadyHasKeepsWhatWasChosenForIt() {
        // Android's own thread was on the list or in the archive already: the one that joins it changes nothing.
        assertEquals(setOf(42L), RcsBusiness.joinedFlags(setOf(42L, a), setOf(a), 42L, fresh = false, every = true))
        assertEquals(emptySet<Long>(), RcsBusiness.joinedFlags(setOf(a), setOf(a), 42L, fresh = false, every = true))
    }

    @Test
    fun nothingJoinedChangesNothing() {
        assertEquals(setOf(7L, a), RcsBusiness.joinedFlags(setOf(7L, a), emptySet(), joined, fresh = true, every = true))
    }

    // --- what the screens call it ------------------------------------------------------------------------------------

    @Test
    fun aBusinessIsShownByItsNameAndAPersonByTheirs() {
        assertEquals("Acme Bank", Store.shown(mapOf("address" to standIn, "name" to null, "business" to "Acme Bank")))
        assertEquals("Maya", Store.shown(mapOf("address" to "+15551230001", "name" to "Maya")))
        assertEquals("+15551230001", Store.shown(mapOf("address" to "+15551230001", "name" to null)))
        // No name known and a code that cannot be read: the address, as before.
        assertEquals("a1b8@bot.rcs.google.com", Store.shown(mapOf("address" to "a1b8@bot.rcs.google.com", "name" to null, "business" to null)))
    }
}
