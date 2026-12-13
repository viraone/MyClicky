package com.local.clickyremote

import android.content.SharedPreferences
import android.net.Uri
import android.util.Base64
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull

private data class Notice(val id: Int, val message: String, val ok: Boolean, val seconds: Double)

@Composable
fun RemoteScreen(client: ClickyClient, prefs: SharedPreferences) {
    val status by client.status.collectAsStateWithLifecycle()
    val peekyLayout by client.peekyLayout.collectAsStateWithLifecycle()
    val talkMessage by client.talkMessage.collectAsStateWithLifecycle()
    val pendingConfirm by client.pendingConfirm.collectAsStateWithLifecycle()
    val pendingChoice by client.pendingChoice.collectAsStateWithLifecycle()
    val unlinkedSends by client.unlinkedSends.collectAsStateWithLifecycle()
    val youTubeDesktop by client.youTubeDesktop.collectAsStateWithLifecycle()

    var statusText by rememberSaveable { mutableStateOf("Ready") }
    var autoSend by rememberSaveable { mutableStateOf(prefs.getBoolean("claudePasteAutoSend", true)) }
    var qwenAutoSend by rememberSaveable { mutableStateOf(true) }
    var page by rememberSaveable { mutableStateOf(prefs.getString("page", "PEEKY") ?: "PEEKY") }
    var notice by remember { mutableStateOf<Notice?>(null) }
    var noticeCount by remember { mutableIntStateOf(0) }

    fun showNotice(message: String, ok: Boolean, seconds: Double) {
        noticeCount += 1
        notice = Notice(noticeCount, message, ok, seconds)
    }

    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var saving by remember { mutableStateOf(false) }
    var cameraUri by rememberSaveable { mutableStateOf<Uri?>(null) }

    // Shrinks the picture and sends it to the Mac, which saves it and replies with SAVE_PHOTO_STATUS.
    fun sendPhoto(uri: Uri) {
        scope.launch {
            saving = true
            statusText = "Sending photo to VIRADETH_RESUME on your Mac…"
            val jpeg = withContext(Dispatchers.IO) { PhotoSender.jpegForSending(context, uri) }
            if (jpeg == null) {
                statusText = "Couldn't read that photo — try another one"
            } else {
                // The camera app can push this app out of memory on a small tablet; give the link a moment to come back.
                withTimeoutOrNull(8000) { client.status.first { it == LinkStatus.CONNECTED } }
                val encoded = withContext(Dispatchers.Default) { Base64.encodeToString(jpeg, Base64.NO_WRAP) }
                client.savePhoto(encoded)
                statusText = "Photo sent (${jpeg.size / 1024} KB) — saving to VIRADETH_RESUME…"
            }
            saving = false
        }
    }

    val pickPhoto = rememberLauncherForActivityResult(ActivityResultContracts.GetContent()) { uri ->
        if (uri != null) sendPhoto(uri)
    }
    val takePhoto = rememberLauncherForActivityResult(ActivityResultContracts.TakePicture()) { taken ->
        val uri = cameraUri
        if (taken && uri != null) sendPhoto(uri)
    }

    // A notice goes away by itself after its time is up.
    LaunchedEffect(notice?.id) {
        val shown = notice ?: return@LaunchedEffect
        delay((shown.seconds * 1000).toLong())
        if (notice?.id == shown.id) notice = null
    }

    // STATUS and READ lines from the Mac show in the header.
    LaunchedEffect(talkMessage) {
        if (talkMessage.isNotEmpty()) statusText = talkMessage
    }

    // A key was pressed with no Mac on the line: say so instead of looking dead.
    LaunchedEffect(unlinkedSends) {
        if (unlinkedSends > 0) showNotice("Not linked to the Mac — reconnecting…", false, 2.5)
    }

    // While the YOUTUBE page is showing, ask the Mac what YouTube Desktop is doing; while it is not open, ask again every 5 s.
    val youTubeClosed = youTubeDesktop == null || youTubeDesktop?.status == "CLOSED"
    LaunchedEffect(page, status, youTubeClosed) {
        if (page != "YOUTUBE" || status != LinkStatus.CONNECTED) return@LaunchedEffect
        client.youTubeDesktop("HELLO")
        while (youTubeClosed) {
            delay(5000)
            client.youTubeDesktop("HELLO")
        }
    }

    // The Mac's answer to CAPTURE, ENTIRE SCREEN, CLAUDE PASTE, PEEKY CAPTURE and photos.
    LaunchedEffect(client) {
        client.commandStatus.collect { s ->
            statusText = (if (s.ok) "✓ " else "⚠ ") + s.message
            when (s.kind) {
                MacMessage.CommandStatus.Kind.SAVE_PHOTO ->
                    showNotice(if (s.ok) "Added to VIRADETH_RESUME on your Desktop" else s.message, s.ok, if (s.ok) 2.4 else 3.5)
                MacMessage.CommandStatus.Kind.CLAUDE_PASTE ->
                    showNotice(s.message, s.ok, if (s.ok) 2.4 else 4.0)
                else ->
                    showNotice(s.message, s.ok, if (s.ok) 2.4 else 3.5)
            }
        }
    }

    Box(Modifier.fillMaxSize().background(Snes.body).safeDrawingPadding().padding(12.dp)) {
        Column(Modifier.fillMaxSize()) {
            Header(linked = status == LinkStatus.CONNECTED, statusText = statusText)
            PageTabs(page = page, onPick = {
                page = it
                prefs.edit().putString("page", it).apply()
            })
            Box(Modifier.fillMaxWidth().weight(1f)) {
                if (page == "YOUTUBE") {
                    YouTubeDesktopPad(
                        client = client,
                        state = youTubeDesktop,
                        onStatus = { statusText = it },
                        modifier = Modifier.fillMaxSize(),
                    )
                } else if (page == "QWEN CHAT VIEWER") {
                    QwenChatPad(
                        client = client,
                        peekyIsOpen = peekyLayout == "STRIP" || peekyLayout == "EXPANDED",
                        autoSend = qwenAutoSend,
                        onAutoSendChange = { qwenAutoSend = it },
                        saving = saving,
                        onPhotos = {
                            try {
                                pickPhoto.launch("image/*")
                            } catch (e: Exception) {
                                showNotice("No photo app found on this tablet", false, 2.5)
                            }
                        },
                        onCamera = {
                            try {
                                val uri = PhotoSender.newCameraUri(context)
                                cameraUri = uri
                                takePhoto.launch(uri)
                            } catch (e: Exception) {
                                statusText = "No camera available on this device"
                            }
                        },
                        onStatus = { statusText = it },
                        modifier = Modifier.fillMaxSize(),
                    )
                } else MobilePeekyPad(
                    client = client,
                    peekyIsOpen = peekyLayout == "STRIP" || peekyLayout == "EXPANDED",
                    autoSend = autoSend,
                    onAutoSendChange = {
                        autoSend = it
                        prefs.edit().putBoolean("claudePasteAutoSend", it).apply()
                    },
                    saving = saving,
                    onPhotos = {
                        try {
                            pickPhoto.launch("image/*")
                        } catch (e: Exception) {
                            showNotice("No photo app found on this tablet", false, 2.5)
                        }
                    },
                    onCamera = {
                        try {
                            val uri = PhotoSender.newCameraUri(context)
                            cameraUri = uri
                            takePhoto.launch(uri)
                        } catch (e: Exception) {
                            statusText = "No camera available on this device"
                        }
                    },
                    onStatus = { statusText = it },
                    modifier = Modifier.fillMaxSize(),
                )
                pendingConfirm?.let { confirm ->
                    ConfirmCard(
                        confirm = confirm,
                        onAnswer = { yes -> client.respondConfirm(yes) },
                        modifier = Modifier.fillMaxSize().padding(top = 12.dp),
                    )
                }
                pendingChoice?.let { choice ->
                    ChoiceCard(
                        choice = choice,
                        onPick = { index ->
                            statusText = if (index != null) "Picked ${choice.options[index]}" else "Cancelled"
                            client.respondChoice(index)
                        },
                        modifier = Modifier.fillMaxSize().padding(top = 12.dp),
                    )
                }
            }
        }
        notice?.let { shown ->
            NoticeToast(shown, Modifier.align(Alignment.BottomCenter).padding(bottom = 16.dp))
        }
    }
}

/** The tabs that switch between the remote's pages. */
@Composable
private fun PageTabs(page: String, onPick: (String) -> Unit) {
    Row(Modifier.fillMaxWidth().padding(top = 8.dp).height(44.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        for (id in listOf("PEEKY", "YOUTUBE", "QWEN CHAT VIEWER")) {
            val on = page == id
            Box(
                Modifier.weight(1f).fillMaxHeight().clip(RoundedCornerShape(10.dp)).background(if (on) Snes.purple else Snes.bodyDark).clickable { onPick(id) },
                contentAlignment = Alignment.Center,
            ) {
                Text(id, color = if (on) Color.White else Snes.text, fontWeight = FontWeight.Bold, fontSize = 15.sp)
            }
        }
    }
}

@Composable
private fun Header(linked: Boolean, statusText: String) {
    val shape = RoundedCornerShape(8.dp)
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .background(Snes.bodyLight, shape)
            .border(1.dp, Color.Black.copy(alpha = 0.12f), shape)
            .padding(10.dp),
        verticalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            Box(Modifier.size(8.dp).background(if (linked) Snes.green else Snes.yellow, CircleShape))
            Text(
                if (linked) "Mac linked" else "Finding Mac…",
                color = Snes.text.copy(alpha = 0.8f),
                fontSize = 13.sp,
                fontFamily = FontFamily.Monospace,
                fontWeight = FontWeight.SemiBold,
                maxLines = 1,
            )
            Spacer(Modifier.weight(1f))
            Text(
                "PEEKY",
                color = Snes.purple,
                fontSize = 14.sp,
                fontFamily = FontFamily.Monospace,
                fontWeight = FontWeight.Black,
                fontStyle = FontStyle.Italic,
                letterSpacing = 1.sp,
            )
        }
        Text(
            statusText,
            color = Snes.text.copy(alpha = 0.65f),
            fontSize = 14.sp,
            lineHeight = 18.sp,
            fontFamily = FontFamily.Monospace,
            minLines = 2,
            maxLines = 3,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.fillMaxWidth(),
        )
    }
}

@Composable
private fun NoticeToast(notice: Notice, modifier: Modifier = Modifier) {
    val shape = RoundedCornerShape(18.dp)
    Row(
        modifier = modifier
            .padding(horizontal = 24.dp)
            .shadow(10.dp, shape)
            .background(Color.Black.copy(alpha = 0.92f), shape)
            .padding(horizontal = 16.dp, vertical = 11.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalAlignment = Alignment.Top,
    ) {
        Icon(
            if (notice.ok) Icons.Filled.CheckCircle else Icons.Filled.Warning,
            contentDescription = null,
            tint = if (notice.ok) Snes.green.lighter(0.25f) else Snes.yellow,
            modifier = Modifier.size(20.dp),
        )
        Text(
            notice.message,
            color = Color.White,
            fontSize = 16.sp,
            lineHeight = 20.sp,
            fontWeight = FontWeight.SemiBold,
            maxLines = 4,
            overflow = TextOverflow.Ellipsis,
        )
    }
}
