package com.local.clickyremote

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardReturn
import androidx.compose.material.icons.automirrored.filled.Send
import androidx.compose.material.icons.filled.CenterFocusWeak
import androidx.compose.material.icons.filled.CloseFullscreen
import androidx.compose.material.icons.filled.CloudUpload
import androidx.compose.material.icons.filled.DesktopWindows
import androidx.compose.material.icons.filled.Keyboard
import androidx.compose.material.icons.filled.Mic
import androidx.compose.material.icons.filled.OpenInFull
import androidx.compose.material.icons.filled.PhotoCamera
import androidx.compose.material.icons.filled.PhotoLibrary
import androidx.compose.material.icons.filled.WebAsset
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp

@Composable
fun MobilePeekyPad(
    client: ClickyClient,
    peekyIsOpen: Boolean,
    autoSend: Boolean,
    onAutoSendChange: (Boolean) -> Unit,
    saving: Boolean,
    onPhotos: () -> Unit,
    onCamera: () -> Unit,
    onStatus: (String) -> Unit,
    modifier: Modifier = Modifier,
) {
    BoxWithConstraints(modifier) {
        val isLandscape = maxWidth > maxHeight
        val scale = (minOf(maxWidth, maxHeight).value / 390f).coerceIn(1f, 1.6f)
        val gap = if (isLandscape) 8.dp else 12.dp
        val topGap = if (isLandscape) 8.dp else 6.dp
        val topInset = if (isLandscape) 8.dp else 12.dp
        val topH = if (isLandscape) maxOf(56.dp, (maxHeight - topInset - gap * 3) / 4) else 96.dp * scale
        Column(
            modifier = Modifier.fillMaxSize().padding(top = topInset),
            verticalArrangement = Arrangement.spacedBy(gap),
        ) {
            Row(Modifier.fillMaxWidth().height(topH), horizontalArrangement = Arrangement.spacedBy(topGap)) {
                PadKey(
                    label = if (autoSend) "AUTO-SEND\nON" else "AUTO-SEND\nOFF",
                    icon = if (autoSend) Icons.AutoMirrored.Filled.KeyboardReturn else Icons.Filled.Keyboard,
                    tint = if (autoSend) Snes.green else Snes.key,
                    modifier = Modifier.weight(1f).fillMaxHeight(),
                    compact = true,
                    scale = scale,
                    onClick = {
                        val next = !autoSend
                        onAutoSendChange(next)
                        onStatus(if (next) "Auto-send ON — CLAUDE PASTE pastes the image and presses Enter" else "Auto-send OFF — CLAUDE PASTE leaves the image in Claude's chat for you to type and send")
                    }
                )
                PadKey(
                    label = "CAPTURE",
                    icon = Icons.Filled.CenterFocusWeak,
                    tint = Snes.blue,
                    modifier = Modifier.weight(1f).fillMaxHeight(),
                    compact = true,
                    scale = scale,
                    onClick = {
                        client.capture()
                        onStatus("Capture — drag a region on your Mac, or tap CAPTURE again to cancel")
                    }
                )
                PadKey(
                    label = "ENTIRE\nSCREEN",
                    icon = Icons.Filled.DesktopWindows,
                    tint = Snes.purple,
                    modifier = Modifier.weight(1f).fillMaxHeight(),
                    compact = true,
                    scale = scale,
                    onClick = {
                        client.entireScreen()
                        onStatus("Copying your Chrome screen to the Mac clipboard…")
                    }
                )
                PadKey(
                    label = "CLAUDE\nPASTE",
                    icon = Icons.AutoMirrored.Filled.Send,
                    tint = Snes.claude,
                    modifier = Modifier.weight(1f).fillMaxHeight(),
                    compact = true,
                    scale = scale,
                    onClick = {
                        client.claudePaste(autoSend)
                        onStatus(if (autoSend) "Sending the clipboard image into Claude on your Mac…" else "Pasting the clipboard image into Claude on your Mac — not sending it…")
                    }
                )
            }
            Row(Modifier.fillMaxWidth().weight(1f), horizontalArrangement = Arrangement.spacedBy(gap)) {
                PadKey(
                    label = if (saving) "SAVING…" else "PHOTOS",
                    icon = if (saving) Icons.Filled.CloudUpload else Icons.Filled.PhotoLibrary,
                    tint = Snes.blue,
                    modifier = Modifier.weight(1f).fillMaxHeight(),
                    enabled = !saving,
                    active = saving,
                    scale = scale,
                    onClick = { onPhotos() }
                )
                PadKey(
                    label = "PEEKY\nCAPTURE",
                    icon = Icons.Filled.WebAsset,
                    tint = Snes.purple,
                    modifier = Modifier.weight(1f).fillMaxHeight(),
                    compact = true,
                    enabled = !saving,
                    scale = scale,
                    onClick = {
                        client.peekyCapture()
                        onStatus("Showing your last photo in Peeky Capture on your Mac…")
                    }
                )
                PadKey(
                    label = "ENTER",
                    icon = Icons.AutoMirrored.Filled.KeyboardReturn,
                    tint = Snes.talk,
                    modifier = Modifier.weight(1f).fillMaxHeight(),
                    scale = scale,
                    onClick = {
                        client.enter()
                        onStatus("Enter pressed on your Mac")
                    }
                )
            }
            Row(Modifier.fillMaxWidth().weight(1f), horizontalArrangement = Arrangement.spacedBy(gap)) {
                PadKey(
                    label = "CAMERA",
                    icon = Icons.Filled.PhotoCamera,
                    tint = Snes.purple,
                    modifier = Modifier.weight(1f).fillMaxHeight(),
                    enabled = !saving,
                    scale = scale,
                    onClick = { onCamera() }
                )
                PadKey(
                    label = if (peekyIsOpen) "COLLAPSE" else "EXPAND",
                    icon = if (peekyIsOpen) Icons.Filled.CloseFullscreen else Icons.Filled.OpenInFull,
                    tint = Snes.green,
                    modifier = Modifier.weight(1f).fillMaxHeight(),
                    scale = scale,
                    onClick = {
                        if (peekyIsOpen) {
                            client.minimize()
                            onStatus("Peeky minimized to the corner on your Mac — tap EXPAND to bring it back")
                        } else {
                            client.expand()
                            onStatus("Peeky is open on your Mac")
                        }
                    }
                )
            }
            PadKey(
                label = "TALK",
                icon = Icons.Filled.Mic,
                tint = Snes.red,
                modifier = Modifier.fillMaxWidth().weight(1f),
                scale = scale,
                onClick = {
                    client.talk()
                    onStatus("Pressing the microphone in Claude on your Mac…")
                }
            )
        }
    }
}
