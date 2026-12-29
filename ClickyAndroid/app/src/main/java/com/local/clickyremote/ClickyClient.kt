package com.local.clickyremote

import java.io.BufferedReader
import java.io.IOException
import java.io.InputStreamReader
import java.io.OutputStream
import java.net.InetSocketAddress
import java.net.Socket
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.update

enum class LinkStatus { SEARCHING, CONNECTED }
data class PendingConfirm(val id: String, val question: String, val sendTo: String? = null, val runIn: String? = null)
data class PendingChoice(val id: String, val question: String, val options: List<String>)

class ClickyClient(
    private val finder: MacFinder,
    private val pingIntervalMs: Long = 4000,
    private val connectTimeoutMs: Int = 6000,
) {
    /** Speaks a message aloud. Set by the app; does nothing by default. */
    @Volatile var speak: (String) -> Unit = {}

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val writeDispatcher = Dispatchers.IO.limitedParallelism(1)
    private val lock = Any()
    @Volatile private var endpoints: List<MacEndpoint> = emptyList()
    private var socket: Socket? = null
    private var output: OutputStream? = null
    private var loopJob: Job? = null
    @Volatile private var lastUnlinkedNudgeMs = 0L

    private val _status = MutableStateFlow(LinkStatus.SEARCHING)
    val status: StateFlow<LinkStatus> = _status
    private val _talkMessage = MutableStateFlow("")
    val talkMessage: StateFlow<String> = _talkMessage
    private val _pendingConfirm = MutableStateFlow<PendingConfirm?>(null)
    val pendingConfirm: StateFlow<PendingConfirm?> = _pendingConfirm
    private val _pendingChoice = MutableStateFlow<PendingChoice?>(null)
    val pendingChoice: StateFlow<PendingChoice?> = _pendingChoice
    private val _screenCount = MutableStateFlow(1)
    val screenCount: StateFlow<Int> = _screenCount
    private val _currentScreen = MutableStateFlow(0)
    val currentScreen: StateFlow<Int> = _currentScreen
    private val _peekyLayout = MutableStateFlow("HIDDEN")
    val peekyLayout: StateFlow<String> = _peekyLayout
    /** What the YouTube Desktop app on the Mac is doing; null until the Mac has said. */
    private val _youTubeDesktop = MutableStateFlow<MacMessage.YouTubeDesktop?>(null)
    val youTubeDesktop: StateFlow<MacMessage.YouTubeDesktop?> = _youTubeDesktop
    /** Goes up by one each time a key is pressed while the Mac is not linked. */
    private val _unlinkedSends = MutableStateFlow(0)
    val unlinkedSends: StateFlow<Int> = _unlinkedSends
    private val _commandStatus = MutableSharedFlow<MacMessage.CommandStatus>(extraBufferCapacity = 16)
    val commandStatus: SharedFlow<MacMessage.CommandStatus> = _commandStatus
    /** Lines this class does not handle itself (for example "STOP"). */
    private val _otherMessages = MutableSharedFlow<String>(extraBufferCapacity = 16)
    val otherMessages: SharedFlow<String> = _otherMessages

    fun start() {
        synchronized(lock) {
            if (loopJob?.isActive == true) return
            finder.start { list -> endpoints = list }
            loopJob = scope.launch { runLoop() }
        }
    }

    fun stop() {
        val job: Job?
        val s: Socket?
        synchronized(lock) {
            job = loopJob
            loopJob = null
            s = socket
        }
        job?.cancel()
        if (s != null) closeSocket(s)
        finder.stop()
        endpoints = emptyList()
        _status.value = LinkStatus.SEARCHING
    }

    /** A full reset: used when the app comes back to the front, or a key is pressed with no Mac linked. */
    fun resume() {
        stop()
        start()
    }

    private suspend fun runLoop() {
        var attempt = 0
        var emptyPolls = 0
        while (currentCoroutineContext().isActive) {
            val endpoint = endpoints.firstOrNull()
            if (endpoint == null) {
                delay(250)
                emptyPolls += 1
                if (emptyPolls >= 80) {
                    // 20 s with nothing found: the search itself may be stale, so start it again.
                    emptyPolls = 0
                    finder.stop()
                    finder.start { list -> endpoints = list }
                }
                continue
            }
            emptyPolls = 0
            val wasConnected = runConnection(endpoint)
            if (!currentCoroutineContext().isActive) return
            _status.value = LinkStatus.SEARCHING
            if (wasConnected) attempt = 0
            val seconds = minOf(8.0, 0.5 * Math.pow(2.0, attempt.toDouble()))
            attempt += 1
            delay((seconds * 1000).toLong())
        }
    }

    /** Connects, reads lines until the link ends. Returns true if the link was up at any point. */
    private suspend fun runConnection(endpoint: MacEndpoint): Boolean {
        val s = Socket()
        try {
            s.tcpNoDelay = true
            s.keepAlive = true
            s.connect(InetSocketAddress(endpoint.host, endpoint.port), connectTimeoutMs)
        } catch (e: Exception) {
            try { s.close() } catch (_: IOException) {}
            return false
        }
        val out = s.getOutputStream()
        synchronized(lock) {
            socket = s
            output = out
        }
        if (!currentCoroutineContext().isActive) {
            closeSocket(s)
            return false
        }
        _status.value = LinkStatus.CONNECTED
        val ping = scope.launch {
            while (isActive) {
                delay(pingIntervalMs)
                send("PING")
            }
        }
        try {
            val reader = BufferedReader(InputStreamReader(s.getInputStream(), Charsets.UTF_8), 65536)
            while (true) {
                val line = reader.readLine() ?: break
                handleLine(line)
            }
        } catch (e: IOException) {
            // The link dropped; the loop reconnects.
        } finally {
            ping.cancel()
            closeSocket(s)
        }
        return true
    }

    private fun closeSocket(s: Socket) {
        synchronized(lock) {
            if (socket === s) {
                socket = null
                output = null
            }
        }
        try { s.close() } catch (_: IOException) {}
    }

    fun send(command: String) {
        val s: Socket?
        val out: OutputStream?
        synchronized(lock) {
            s = socket
            out = if (_status.value == LinkStatus.CONNECTED) output else null
        }
        if (s == null || out == null) {
            if (command != "PING") reportUnlinkedSend()
            return
        }
        val bytes = (command + "\n").toByteArray(Charsets.UTF_8)
        scope.launch(writeDispatcher) {
            try {
                out.write(bytes)
                out.flush()
            } catch (e: IOException) {
                closeSocket(s)
            }
        }
    }

    private fun reportUnlinkedSend() {
        _unlinkedSends.update { it + 1 }
        val now = System.currentTimeMillis()
        val idle = synchronized(lock) { socket == null }
        if (!idle || now - lastUnlinkedNudgeMs <= 3000) return
        lastUnlinkedNudgeMs = now
        resume()
    }

    private fun handleLine(line: String) {
        when (val m = parseMacMessage(line)) {
            is MacMessage.Status -> {
                _talkMessage.value = m.text
                if (m.spoken) speak(m.text)
            }
            is MacMessage.Confirm -> {
                _pendingConfirm.value = PendingConfirm(m.id, m.question, m.sendTo, m.runIn)
                if (m.sendTo != null) {
                    speak("Send this message to ${m.sendTo}?")
                } else if (m.runIn != null) {
                    speak("Run this in ${m.runIn}?")
                } else {
                    speak(m.question.substringBefore("\n\n"))
                }
            }
            is MacMessage.ConfirmDone -> {
                if (_pendingConfirm.value?.id == m.id) _pendingConfirm.value = null
            }
            is MacMessage.Choose -> {
                _pendingChoice.value = PendingChoice(m.id, m.question, m.options)
                speak(m.question + " " + m.options.joinToString(", or "))
            }
            is MacMessage.ChooseDone -> {
                if (_pendingChoice.value?.id == m.id) _pendingChoice.value = null
            }
            is MacMessage.Screens -> {
                _screenCount.value = m.count
                _currentScreen.value = m.current
            }
            is MacMessage.PeekyLayout -> {
                _peekyLayout.value = m.state
            }
            is MacMessage.YouTubeDesktop -> _youTubeDesktop.value = m
            is MacMessage.CommandStatus -> {
                _commandStatus.tryEmit(m)
            }
            is MacMessage.Other -> {
                _otherMessages.tryEmit(m.line)
            }
            null -> {}
        }
    }

    fun respondConfirm(confirmed: Boolean) {
        val id = _pendingConfirm.value?.id ?: return
        if (confirmed) {
            send("CONFIRM_OK $id")
        } else {
            send("CONFIRM_NO $id")
        }
        _pendingConfirm.value = null
    }

    fun respondChoice(index: Int?) {
        val id = _pendingChoice.value?.id ?: return
        if (index != null) {
            send("CHOOSE_OK $id\t$index")
        } else {
            send("CHOOSE_NO $id")
        }
        _pendingChoice.value = null
    }
}
