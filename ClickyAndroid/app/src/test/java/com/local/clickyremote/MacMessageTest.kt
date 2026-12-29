package com.local.clickyremote

import org.junit.Test
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull

class MacMessageTest {

    @Test
    fun statusLines() {
        assertEquals(
            MacMessage.Status("Saved qw12.png", true),
            parseMacMessage("STATUS Saved qw12.png")
        )
        assertEquals(
            MacMessage.Status("Listening", false),
            parseMacMessage("STATUS_QUIET Listening")
        )
        assertEquals(
            MacMessage.Status("It says hello", true),
            parseMacMessage("READ It says hello")
        )
        assertEquals(
            MacMessage.Status("hi", true),
            parseMacMessage("  STATUS hi \n")
        )
        assertEquals(
            MacMessage.Other("STATUS"),
            parseMacMessage("STATUS")
        )
    }

    @Test
    fun confirmLines() {
        assertEquals(
            MacMessage.Confirm("7", "Delete the file?", null, null),
            parseMacMessage("CONFIRM 7\tDelete the file?")
        )
        assertEquals(
            MacMessage.Confirm("8", "Hi Bob\n\nSee you", "Bob", null),
            parseMacMessage("CONFIRM 8\tHi Bob\u2028\u2028See you\tSEND\tBob")
        )
        assertEquals(
            MacMessage.Confirm("9", "ls -la", null, "Terminal"),
            parseMacMessage("CONFIRM 9\tls -la\tRUN\tTerminal")
        )
        assertNull(parseMacMessage("CONFIRM 5"))
        assertEquals(
            MacMessage.ConfirmDone("7"),
            parseMacMessage("CONFIRM_DONE 7\tYES")
        )
    }

    @Test
    fun chooseLines() {
        assertEquals(
            MacMessage.Choose("3", "Which Bob?", listOf("Bob A", "Bob B")),
            parseMacMessage("CHOOSE 3\tWhich Bob?\tBob A|Bob B")
        )
        assertNull(parseMacMessage("CHOOSE 3\tWhich Bob?"))
        assertEquals(
            MacMessage.ChooseDone("3"),
            parseMacMessage("CHOOSE_DONE 3")
        )
    }

    @Test
    fun screensAndLayout() {
        assertEquals(
            MacMessage.Screens(2, 1),
            parseMacMessage("SCREENS 2 1")
        )
        assertEquals(
            MacMessage.Screens(1, 0),
            parseMacMessage("SCREENS 0 0")
        )
        assertNull(parseMacMessage("SCREENS 2"))
        assertEquals(
            MacMessage.PeekyLayout("COLLAPSED"),
            parseMacMessage("PEEKY_LAYOUT COLLAPSED")
        )
    }

    @Test
    fun commandStatusLines() {
        assertEquals(
            MacMessage.CommandStatus(MacMessage.CommandStatus.Kind.SAVE_PHOTO, true, "Saved qw5.jpg"),
            parseMacMessage("SAVE_PHOTO_STATUS OK\tSaved qw5.jpg")
        )
        assertEquals(
            MacMessage.CommandStatus(MacMessage.CommandStatus.Kind.CLAUDE_PASTE, false, "Claude is not open"),
            parseMacMessage("CLAUDE_PASTE_STATUS FAIL\tClaude is not open")
        )
        assertEquals(
            MacMessage.CommandStatus(MacMessage.CommandStatus.Kind.PEEKY_CAPTURE, true, "Done"),
            parseMacMessage("PEEKY_CAPTURE_STATUS OK\tDone")
        )
        assertEquals(
            MacMessage.CommandStatus(MacMessage.CommandStatus.Kind.SCREENSHOT, true, "Saved qw6.png"),
            parseMacMessage("SCREENSHOT_STATUS OK\tSaved qw6.png")
        )
        assertEquals(
            MacMessage.CommandStatus(MacMessage.CommandStatus.Kind.SHOPIFY, false, "Chrome is closed"),
            parseMacMessage("SHOPIFY_STATUS FAIL\tChrome is closed")
        )
        assertNull(parseMacMessage("SCREENSHOT_STATUS OK"))
    }

    @Test
    fun otherLines() {
        assertEquals(
            MacMessage.Other("STOP"),
            parseMacMessage("STOP")
        )
        assertEquals(
            MacMessage.Other("GMAIL_UNREAD 4"),
            parseMacMessage("GMAIL_UNREAD 4")
        )
        assertNull(parseMacMessage(""))
        assertNull(parseMacMessage("   "))
    }

    @Test
    fun youTubeDesktopLines() {
        assertEquals(
            MacMessage.YouTubeDesktop("PLAYING", 12, 300, "Me at the zoo"),
            parseMacMessage("YTD_STATE PLAYING 12 300 Me at the zoo")
        )
        assertEquals(MacMessage.YouTubeDesktop("IDLE", 0, 0, ""), parseMacMessage("YTD_STATE IDLE 0 0"))
        assertEquals(MacMessage.YouTubeDesktop("CLOSED", 0, 0, ""), parseMacMessage(" YTD_STATE CLOSED 0 0 \n"))
        assertEquals(MacMessage.YouTubeDesktop("PAUSED", 0, 19, "A  B"), parseMacMessage("YTD_STATE PAUSED x 19 A  B"))
        assertNull(parseMacMessage("YTD_STATE DANCING 1 2 x"))
        assertEquals(MacMessage.Other("YTD_STATE"), parseMacMessage("YTD_STATE"))
    }

    @Test
    fun clockTexts() {
        assertEquals("0:00", clockText(0))
        assertEquals("1:05", clockText(65))
        assertEquals("10:00", clockText(600))
        assertEquals("1:02:05", clockText(3725))
        assertEquals("0:00", clockText(-4))
    }
}
