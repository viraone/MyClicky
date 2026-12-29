package com.local.clickyremote

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Close
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

private val cardShape = RoundedCornerShape(20.dp)
private val cardColor = Color(0.07f, 0.07f, 0.09f)

@Composable
fun ConfirmCard(confirm: PendingConfirm, onAnswer: (Boolean) -> Unit, modifier: Modifier = Modifier) {
    val parts = confirm.question.split("\n\n")
    val headline = parts.first()
    val preview = parts.drop(1).joinToString("\n\n").trim()
    val yesLabel = if (confirm.sendTo != null) "Send" else if (confirm.runIn != null) "Run" else "Yes"
    val noLabel = if (confirm.sendTo != null || confirm.runIn != null) "Cancel" else "No"

    Column(
        modifier = modifier
            .background(cardColor, cardShape)
            .border(1.dp, Color.White.copy(alpha = 0.18f), cardShape)
            .pointerInput(Unit) { detectTapGestures { } }
            .padding(22.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        Text(headline, color = Color.White, fontSize = 26.sp, lineHeight = 32.sp, fontWeight = FontWeight.Bold)
        if (preview.isNotEmpty()) {
            Text(
                preview,
                color = Color.White.copy(alpha = 0.85f),
                fontSize = 18.sp,
                lineHeight = 24.sp,
                modifier = Modifier
                    .weight(1f)
                    .fillMaxWidth()
                    .background(Color.White.copy(alpha = 0.08f), RoundedCornerShape(12.dp))
                    .padding(12.dp)
                    .verticalScroll(rememberScrollState()),
            )
        } else {
            Spacer(Modifier.weight(1f))
        }
        Row(
            modifier = Modifier.fillMaxWidth().height(96.dp),
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            PadKey(
                label = noLabel,
                icon = Icons.Filled.Close,
                tint = Snes.red,
                modifier = Modifier.weight(1f).fillMaxHeight(),
                scale = 1.4f,
                onClick = { onAnswer(false) },
            )
            PadKey(
                label = yesLabel,
                icon = Icons.Filled.Check,
                tint = Snes.green,
                modifier = Modifier.weight(1f).fillMaxHeight(),
                scale = 1.4f,
                onClick = { onAnswer(true) },
            )
        }
    }
}

@Composable
fun ChoiceCard(choice: PendingChoice, onPick: (Int?) -> Unit, modifier: Modifier = Modifier) {
    Column(
        modifier = modifier
            .background(cardColor, cardShape)
            .border(1.dp, Color.White.copy(alpha = 0.18f), cardShape)
            .pointerInput(Unit) { detectTapGestures { } }
            .padding(22.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Text(
            choice.question,
            color = Color.White,
            fontSize = 26.sp,
            lineHeight = 32.sp,
            fontWeight = FontWeight.Bold,
            textAlign = TextAlign.Center,
            modifier = Modifier.fillMaxWidth(),
        )
        choice.options.forEachIndexed { index, option ->
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .weight(1f)
                    .clip(cardShape)
                    .background(Snes.green)
                    .clickable { onPick(index) },
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    option,
                    color = Color.White,
                    fontSize = 26.sp,
                    fontWeight = FontWeight.Black,
                    textAlign = TextAlign.Center,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.padding(horizontal = 12.dp),
                )
            }
        }
        PadKey(
            label = "Cancel",
            icon = Icons.Filled.Close,
            tint = Snes.red,
            modifier = Modifier.fillMaxWidth().height(72.dp),
            scale = 1.4f,
            onClick = { onPick(null) },
        )
    }
}
