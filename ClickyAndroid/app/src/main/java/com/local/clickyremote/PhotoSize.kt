package com.local.clickyremote

/** The size to shrink a picture to so its longest side is at most maxSide. Never enlarges; never returns 0. */
fun scaledSize(width: Int, height: Int, maxSide: Int): Pair<Int, Int> {
    val longest = maxOf(width, height, 1)
    val scale = minOf(1.0, maxSide.toDouble() / longest)
    return Pair(
        maxOf(1, Math.round(width * scale).toInt()),
        maxOf(1, Math.round(height * scale).toInt()),
    )
}
