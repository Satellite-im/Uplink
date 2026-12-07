package com.infamousvague.ghostmessaging

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * News from the other side brings an archived conversation back to the list, by way of Google Messages as when a text
 * is delivered to Uplink itself (Matt, 2026-12-07, of two archived texts nobody had read: "all is marked as read but i
 * still see two notifications"). What counts as news, and which conversation comes back, are Store's to say.
 */
class BackFromArchiveTest {
    @Test
    fun theirsJustComeIsNews() {
        // Told of as it came: Uplink notifies of it, whatever Google Messages says of the conversation.
        assertTrue(Store.isNews(fresh = true, out = false, read = false, justNow = true))
        assertTrue(Store.isNews(fresh = true, out = false, read = true, justNow = true))
    }

    @Test
    fun theirsUnreadIsNewsHoweverLateItCame() {
        // Not within the minutes Uplink notifies in, and not read in Google Messages: it came late, or while Uplink
        // was not listening.
        assertTrue(Store.isNews(fresh = true, out = false, read = false, justNow = false))
    }

    @Test
    fun whatGoogleMessagesHasReadIsNoNews() {
        assertFalse(Store.isNews(fresh = true, out = false, read = true, justNow = false))
    }

    @Test
    fun yoursIsNoNews() {
        for (read in listOf(true, false)) for (justNow in listOf(true, false)) {
            assertFalse(Store.isNews(fresh = true, out = true, read = read, justNow = justNow))
        }
    }

    @Test
    fun oneToldOfAgainIsNoNews() {
        // An edit, a reaction, a delivery: kept already.
        for (out in listOf(true, false)) for (read in listOf(true, false)) for (justNow in listOf(true, false)) {
            assertFalse(Store.isNews(fresh = false, out = out, read = read, justNow = justNow))
        }
    }

    @Test
    fun aFirstReadingFindsHistoryAlone() {
        // A phone just paired has no reading before this one: everything it finds is history.
        val now = 1_800_000_000_000L
        assertFalse(Store.cameSince(now, 0L))
        assertFalse(Store.cameSince(now - 86_400_000L, 0L))
    }

    @Test
    fun aLaterReadingFindsWhatCameSinceTheOneBefore() {
        val before = 1_800_000_000_000L
        assertTrue(Store.cameSince(before + 1, before))
        assertTrue(Store.cameSince(before + 3_600_000L, before))
        // Older than the reading before: a conversation's history, read for the first time now.
        assertFalse(Store.cameSince(before - 3_600_000L, before))
        assertFalse(Store.cameSince(before - 86_400_000L, before))
    }

    @Test
    fun fiveMinutesAreAllowedBetweenTheClocks() {
        val before = 1_800_000_000_000L
        assertTrue(Store.cameSince(before, before))
        assertTrue(Store.cameSince(before - 4 * 60_000L, before))
        assertFalse(Store.cameSince(before - 5 * 60_000L, before))
        assertFalse(Store.cameSince(before - 6 * 60_000L, before))
    }

    @Test
    fun onlyAnArchivedConversationComesBack() {
        val archived = setOf(750L, 751L)
        assertEquals(listOf(true, true, false), listOf(750L, 751L, 752L).map { Store.comesBack(it, archived) })
        assertFalse(Store.comesBack(752L, emptySet()))
    }

    @Test
    fun theListItselfIsNoConversation() {
        // -1 is "the list", what a notification names when it cannot say which conversation: never one to bring back.
        assertFalse(Store.comesBack(-1L, setOf(750L)))
        assertFalse(Store.comesBack(-1L, setOf(-1L, 750L)))
    }
}
