package com.infamousvague.ghostmessaging

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * What a friend by username's notification says (Notifier.chat; Matt, 2026-12-07: "I don't see stuff like "new message
 * from tintin" with a message preview or anything"): every unread line, not the newest alone.
 */
class ChatNoticeTest {
    @Test fun everyUnreadLineIsListedOldestFirstWithWhenItWasWritten() {
        val lines = listOf("are you around?" to 1000L, "**call me**" to 2000L)
        assertEquals(listOf("are you around?" to 1000L, "call me" to 2000L), Notifier.chatLines("**call me**", lines, previews = true, now = 9000L))
    }

    @Test fun onlyTheNewestEight() {
        val lines = (1..12).map { "line $it" to it * 1000L }
        val shown = Notifier.chatLines("line 12", lines, previews = true, now = 99_000L)
        assertEquals(8, shown.size)
        assertEquals("line 5" to 5000L, shown.first())
        assertEquals("line 12" to 12_000L, shown.last())
    }

    @Test fun withPreviewsOffItSaysOnlyThatSomethingCameAndWhen() {
        val lines = listOf("the code is 4471" to 1000L, "don\'t share it" to 2000L)
        assertEquals(listOf("New message" to 2000L), Notifier.chatLines("don\'t share it", lines, previews = false, now = 9000L))
        assertEquals(listOf("New message" to 9000L), Notifier.chatLines("the code is 4471", emptyList(), previews = false, now = 9000L))
    }

    @Test fun wordsWithNothingToReadAreNewMessage() {
        assertEquals(listOf("New message" to 1000L, "ok" to 2000L), Notifier.chatLines("ok", listOf("  " to 1000L, "ok" to 2000L), previews = true, now = 9000L))
    }

    @Test fun withNoLinesGivenItSaysTheMessageThatCame() {
        assertEquals(listOf("hello" to 9000L), Notifier.chatLines("*hello*", emptyList(), previews = true, now = 9000L))
    }

    // A friend's conversation is numbered from 2^40, a notification by an int: the fourth friend's was the fourth text
    // conversation's, and each took the other's place.
    @Test fun aFriendsNotificationIsKeptApartFromATextsOfTheSameNumber() {
        assertNull("a text conversation's, as ever", Notifier.tagOf(4))
        assertEquals("chat", Notifier.tagOf(Notifier.CHAT_BASE + 4))
        assertEquals("the two are one number to Android", 4, (Notifier.CHAT_BASE + 4).toInt())
    }
}
