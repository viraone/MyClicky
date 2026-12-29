package com.local.clickyremote

import org.junit.Assert.assertEquals
import org.junit.Test

class PhotoSizeTest {
    @Test
    fun shrinksToLongestSide() {
        assertEquals(Pair(1600, 1200), scaledSize(4000, 3000, 1600))
        assertEquals(Pair(1200, 1600), scaledSize(3000, 4000, 1600))
        assertEquals(Pair(800, 600), scaledSize(800, 600, 1600))
        assertEquals(Pair(1, 1600), scaledSize(1, 5000, 1600))
        assertEquals(Pair(1600, 1599), scaledSize(1601, 1600, 1600))
        assertEquals(Pair(1, 1), scaledSize(0, 0, 1600))
    }
}
