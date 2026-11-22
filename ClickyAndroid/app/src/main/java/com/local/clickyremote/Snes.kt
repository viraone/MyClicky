package com.local.clickyremote

import androidx.compose.ui.graphics.Color

/** The remote's colours: a grey console with coloured keys. Same values as the iPhone remote. */
object Snes {
    val body = Color(0.72f, 0.72f, 0.75f)
    val bodyLight = Color(0.86f, 0.86f, 0.88f)
    val bodyDark = Color(0.62f, 0.62f, 0.66f)
    val key = Color(0.36f, 0.36f, 0.40f)
    val text = Color(0.16f, 0.16f, 0.20f)
    val purple = Color(0.36f, 0.30f, 0.62f)
    val red = Color(0.86f, 0.22f, 0.16f)
    val yellow = Color(0.96f, 0.78f, 0.10f)
    val green = Color(0.16f, 0.62f, 0.36f)
    val blue = Color(0.16f, 0.30f, 0.72f)
    val talk = Color(0.98f, 0.55f, 0.05f)
    val claude = Color(0.85f, 0.42f, 0.28f)
}

/** Blends toward black by amount (0 to 1). */
fun Color.darker(amount: Float): Color {
    val k = 1f - amount
    return Color(red * k, green * k, blue * k, alpha)
}

/** Blends toward white by amount (0 to 1). */
fun Color.lighter(amount: Float): Color =
    Color(red + (1f - red) * amount, green + (1f - green) * amount, blue + (1f - blue) * amount, alpha)
