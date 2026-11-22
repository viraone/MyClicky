package com.local.clickyremote

data class MacEndpoint(val host: String, val port: Int)

/** Looks for the Mac on the local network. */
interface MacFinder {
    /** Starts looking. onChange is called (on any thread) with the whole current list every time it changes. */
    fun start(onChange: (List<MacEndpoint>) -> Unit)
    fun stop()
}
