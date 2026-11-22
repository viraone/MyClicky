package com.local.clickyremote

import java.io.BufferedReader
import java.io.InputStreamReader
import java.net.InetAddress
import java.net.ServerSocket
import java.net.Socket
import java.util.concurrent.CopyOnWriteArrayList
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import org.junit.After
import org.junit.Before
import org.junit.Test
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull

class ClickyClientTest {

    private class FakeFinder(private val list: List<MacEndpoint>) : MacFinder {
        override fun start(onChange: (List<MacEndpoint>) -> Unit) { onChange(list) }
        override fun stop() {}
    }

    private lateinit var server: ServerSocket
    private var client: ClickyClient? = null

    @Before
    fun setUp() {
        server = ServerSocket(0, 5, InetAddress.getByName("127.0.0.1"))
        server.soTimeout = 5000
    }

    @After
    fun tearDown() {
        client?.stop()
        server.close()
    }

    private fun newClient(pingIntervalMs: Long = 4000): ClickyClient {
        val c = ClickyClient(FakeFinder(listOf(MacEndpoint("127.0.0.1", server.localPort))), pingIntervalMs = pingIntervalMs)
        client = c
        return c
    }

    private fun accept(): Socket {
        val s = server.accept()
        s.soTimeout = 5000
        return s
    }

    private fun readerOf(s: Socket) = BufferedReader(InputStreamReader(s.getInputStream(), Charsets.UTF_8))

    /** The next line that is not a PING. */
    private fun readCommand(reader: BufferedReader): String {
        while (true) {
            val line = reader.readLine() ?: throw AssertionError("socket closed")
            if (line != "PING") return line
        }
    }

    private fun writeLine(s: Socket, line: String) {
        s.getOutputStream().write((line + "\n").toByteArray(Charsets.UTF_8))
        s.getOutputStream().flush()
    }

    private fun <T> awaitValue(flow: StateFlow<T>, predicate: (T) -> Boolean): T =
        runBlocking { withTimeout(5000) { flow.first { predicate(it) } } }

    @Test
    fun connectsAndSendsCommands() {
        val c = newClient()
        c.start()
        val mac = accept()
        val r = readerOf(mac)
        awaitValue(c.status) { it == LinkStatus.CONNECTED }

        c.capture()
        assertEquals("CAPTURE", readCommand(r))
        c.claudePaste(true)
        assertEquals("CLAUDE PASTE", readCommand(r))
        c.claudePaste(false)
        assertEquals("CLAUDE PASTE ONLY", readCommand(r))
        c.enter()
        assertEquals("KEY ENTER", readCommand(r))
        c.entireScreen()
        assertEquals("SCREENSHOT CHROME", readCommand(r))
        c.screen(2)
        assertEquals("SCREEN 2", readCommand(r))
        c.talk()
        assertEquals("TALK", readCommand(r))
        c.doc("ASK_TEXT a\nb")
        assertEquals("DOC ASK_TEXT a b", readCommand(r))
    }

    @Test
    fun statusLineUpdatesMessageAndSpeaks() {
        val spoken = CopyOnWriteArrayList<String>()
        val c = newClient()
        c.speak = { spoken.add(it) }
        c.start()
        val mac = accept()
        awaitValue(c.status) { it == LinkStatus.CONNECTED }

        writeLine(mac, "STATUS Saved qw12.png")
        awaitValue(c.talkMessage) { it == "Saved qw12.png" }
        writeLine(mac, "STATUS_QUIET Listening")
        awaitValue(c.talkMessage) { it == "Listening" }
        assertEquals(listOf("Saved qw12.png"), spoken.toList())
    }

    @Test
    fun confirmAndChoosePrompts() {
        val spoken = CopyOnWriteArrayList<String>()
        val c = newClient()
        c.speak = { spoken.add(it) }
        c.start()
        val mac = accept()
        val r = readerOf(mac)
        awaitValue(c.status) { it == LinkStatus.CONNECTED }

        writeLine(mac, "CONFIRM 7\tDelete the file?")
        assertEquals(PendingConfirm("7", "Delete the file?"), awaitValue(c.pendingConfirm) { it != null })
        c.respondConfirm(true)
        assertEquals("CONFIRM_OK 7", readCommand(r))
        assertNull(c.pendingConfirm.value)

        writeLine(mac, "CHOOSE 3\tWhich Bob?\tBob A|Bob B")
        assertEquals(PendingChoice("3", "Which Bob?", listOf("Bob A", "Bob B")), awaitValue(c.pendingChoice) { it != null })
        c.respondChoice(1)
        assertEquals("CHOOSE_OK 3\t1", readCommand(r))
        assertNull(c.pendingChoice.value)
        assertEquals(listOf("Delete the file?", "Which Bob? Bob A, or Bob B"), spoken.toList())
    }

    @Test
    fun sendsPing() {
        val c = newClient(pingIntervalMs = 100)
        c.start()
        val mac = accept()
        assertEquals("PING", readerOf(mac).readLine())
    }

    @Test
    fun reconnectsAfterTheMacDrops() {
        val c = newClient()
        c.start()
        val first = accept()
        awaitValue(c.status) { it == LinkStatus.CONNECTED }
        first.close()
        awaitValue(c.status) { it == LinkStatus.SEARCHING }
        val second = accept()
        awaitValue(c.status) { it == LinkStatus.CONNECTED }
        c.capture()
        assertEquals("CAPTURE", readCommand(readerOf(second)))
    }

    @Test
    fun keyWithNoMacCountsAsUnlinked() {
        val c = ClickyClient(FakeFinder(emptyList()))
        client = c
        c.start()
        c.capture()
        c.send("PING")
        c.capture()
        assertEquals(2, c.unlinkedSends.value)
    }
}
