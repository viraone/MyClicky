package com.local.clickyremote

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

/** The YOUTUBE page: drives the YouTube Desktop app on the Mac and shows what it is playing. */
@Composable
fun YouTubeDesktopPad(
    client: ClickyClient,
    state: MacMessage.YouTubeDesktop?,
    onStatus: (String) -> Unit,
    modifier: Modifier = Modifier,
) {
    var query by rememberSaveable { mutableStateOf("") }
    val focusManager = LocalFocusManager.current
    val playing = state?.status == "PLAYING"
    fun go() {
        val q = query.trim()
        if (q.isNotEmpty()) {
            client.youTubeDesktop("SEARCH $q")
            onStatus("Searching YouTube for $q")
            focusManager.clearFocus()
        }
    }
    val onOpen: () -> Unit = {
        client.youTubeDesktop("OPEN")
        onStatus("Opening YouTube Desktop on the Mac…")
    }
    BoxWithConstraints(modifier) {
        val isLandscape = maxWidth > maxHeight
        val scale = (minOf(maxWidth, maxHeight).value / 390f).coerceIn(1f, 1.6f)
        val gap = 8.dp
        if (isLandscape) {
            // wide screen: what is playing and the player keys on the left, search and the arrows on the right
            Row(Modifier.fillMaxSize().padding(top = 12.dp), horizontalArrangement = Arrangement.spacedBy(gap)) {
                Column(Modifier.weight(1f).fillMaxHeight(), verticalArrangement = Arrangement.spacedBy(gap)) {
                    NowPlayingStrip(state, onOpen)
                    ShortcutRow(client, scale, gap)
                    PlayerRows(client, scale, gap, playing)
                }
                Column(Modifier.weight(1f).fillMaxHeight(), verticalArrangement = Arrangement.spacedBy(gap)) {
                    SearchRow(query, { query = it }, { go() }, scale, gap)
                    ArrowRows(client, scale, gap)
                }
            }
        } else {
            Column(Modifier.fillMaxSize().padding(top = 12.dp), verticalArrangement = Arrangement.spacedBy(gap)) {
                NowPlayingStrip(state, onOpen)
                SearchRow(query, { query = it }, { go() }, scale, gap)
                ShortcutRow(client, scale, gap)
                ArrowRows(client, scale, gap)
                PlayerRows(client, scale, gap, playing)
            }
        }
    }
}

/** The search box and its GO key. */
@Composable
private fun SearchRow(query: String, onQuery: (String) -> Unit, onGo: () -> Unit, scale: Float, gap: Dp) {
    Row(Modifier.fillMaxWidth().height(56.dp), horizontalArrangement = Arrangement.spacedBy(gap), verticalAlignment = Alignment.CenterVertically) {
        OutlinedTextField(
            value = query,
            onValueChange = onQuery,
            singleLine = true,
            placeholder = { Text("Search YouTube") },
            keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
            keyboardActions = KeyboardActions(onSearch = { onGo() }),
            modifier = Modifier.weight(1f),
        )
        PadKey(label = "GO", icon = Icons.Filled.Search, tint = Snes.red, modifier = Modifier.width(96.dp).fillMaxHeight(), compact = true, scale = scale, onClick = onGo)
    }
}

/** One row of keys that shares the column's height with the other rows. */
@Composable
private fun ColumnScope.KeyRow(gap: Dp, content: @Composable RowScope.() -> Unit) {
    Row(Modifier.fillMaxWidth().weight(1f), horizontalArrangement = Arrangement.spacedBy(gap), content = content)
}

/** HOME, SUBS, LATER, LISTS (the Playlists page). */
@Composable
private fun ColumnScope.ShortcutRow(client: ClickyClient, scale: Float, gap: Dp) {
    KeyRow(gap) {
        RemoteKey(client, scale, "HOME", Icons.Filled.Home, Snes.purple, "HOME")
        RemoteKey(client, scale, "SUBS", Icons.Filled.Subscriptions, Snes.purple, "SUBS")
        RemoteKey(client, scale, "LATER", Icons.Filled.WatchLater, Snes.purple, "LATER")
        RemoteKey(client, scale, "LISTS", Icons.Filled.VideoLibrary, Snes.purple, "PLAYLISTS")
    }
}

/** The arrows, SELECT and BACK: three rows. */
@Composable
private fun ColumnScope.ArrowRows(client: ClickyClient, scale: Float, gap: Dp) {
    KeyRow(gap) {
        Spacer(Modifier.weight(1f))
        RemoteKey(client, scale, "UP", Icons.Filled.KeyboardArrowUp, Snes.key, "UP")
        RemoteKey(client, scale, "BACK", Icons.Filled.ArrowBack, Snes.key, "GO_BACK")
    }
    KeyRow(gap) {
        RemoteKey(client, scale, "LEFT", Icons.Filled.KeyboardArrowLeft, Snes.key, "LEFT")
        RemoteKey(client, scale, "SELECT", Icons.Filled.CheckCircle, Snes.green, "SELECT")
        RemoteKey(client, scale, "RIGHT", Icons.Filled.KeyboardArrowRight, Snes.key, "RIGHT")
    }
    KeyRow(gap) {
        Spacer(Modifier.weight(1f))
        RemoteKey(client, scale, "DOWN", Icons.Filled.KeyboardArrowDown, Snes.key, "DOWN")
        Spacer(Modifier.weight(1f))
    }
}

/** The player keys: three rows. */
@Composable
private fun ColumnScope.PlayerRows(client: ClickyClient, scale: Float, gap: Dp, playing: Boolean) {
    KeyRow(gap) {
        RemoteKey(client, scale, "-10 s", Icons.Filled.Replay10, Snes.blue, "BACK10")
        RemoteKey(client, scale, if (playing) "PAUSE" else "PLAY", if (playing) Icons.Filled.Pause else Icons.Filled.PlayArrow, Snes.red, "PLAYPAUSE")
        RemoteKey(client, scale, "+10 s", Icons.Filled.Forward10, Snes.blue, "FWD10")
    }
    KeyRow(gap) {
        RemoteKey(client, scale, "PREV", Icons.Filled.SkipPrevious, Snes.key, "PREV")
        RemoteKey(client, scale, "FULL", Icons.Filled.Fullscreen, Snes.yellow, "FULL")
        RemoteKey(client, scale, "NEXT", Icons.Filled.SkipNext, Snes.key, "NEXT")
    }
    KeyRow(gap) {
        RemoteKey(client, scale, "VOL -", Icons.Filled.VolumeDown, Snes.key, "VOL_DOWN")
        RemoteKey(client, scale, "MUTE", Icons.Filled.VolumeOff, Snes.key, "MUTE")
        RemoteKey(client, scale, "VOL +", Icons.Filled.VolumeUp, Snes.key, "VOL_UP")
    }
}

/** The strip at the top: what is playing, or a way to open the app when it is closed. */
@Composable
private fun NowPlayingStrip(state: MacMessage.YouTubeDesktop?, onOpen: () -> Unit) {
    Box(Modifier.fillMaxWidth().clip(RoundedCornerShape(10.dp)).background(Snes.bodyLight).padding(10.dp)) {
        if (state == null || state.status == "CLOSED") {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("YouTube Desktop is not open on the Mac", color = Snes.text, fontSize = 15.sp, modifier = Modifier.weight(1f))
                Box(Modifier.clip(RoundedCornerShape(8.dp)).background(Snes.red).clickable { onOpen() }.padding(horizontal = 14.dp, vertical = 10.dp)) {
                    Text("OPEN", color = Color.White, fontWeight = FontWeight.Bold, fontSize = 15.sp)
                }
            }
        } else {
            val line = if (state.status == "IDLE") "Pick a video with the arrows and SELECT"
            else (if (state.status == "PLAYING") "Playing" else "Paused") + "  " + clockText(state.position) + (if (state.duration > 0) " / " + clockText(state.duration) else "")
            val fraction = if (state.duration > 0) (state.position.toFloat() / state.duration).coerceIn(0f, 1f) else 0f
            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(if (state.title.isNotBlank()) state.title else "Nothing playing", color = Snes.text, fontWeight = FontWeight.Bold, fontSize = 16.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                Text(line, color = Snes.text, fontSize = 13.sp)
                Box(Modifier.fillMaxWidth().height(4.dp).clip(RoundedCornerShape(2.dp)).background(Snes.bodyDark)) {
                    Box(Modifier.fillMaxWidth(fraction).fillMaxHeight().background(Snes.red))
                }
            }
        }
    }
}

/** One key of the YOUTUBE page: sends its action to the Mac. */
@Composable
private fun RowScope.RemoteKey(client: ClickyClient, scale: Float, label: String, icon: ImageVector, tint: Color, action: String) {
    PadKey(label = label, icon = icon, tint = tint, modifier = Modifier.weight(1f).fillMaxHeight(), compact = true, scale = scale, onClick = { client.youTubeDesktop(action) })
}
