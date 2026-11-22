package com.local.clickyremote

sealed interface MacMessage {
    /** STATUS (spoken = true), STATUS_QUIET (spoken = false), READ (spoken = true). */
    data class Status(val text: String, val spoken: Boolean) : MacMessage
    data class Confirm(val id: String, val question: String, val sendTo: String?, val runIn: String?) : MacMessage
    data class ConfirmDone(val id: String) : MacMessage
    data class Choose(val id: String, val question: String, val options: List<String>) : MacMessage
    data class ChooseDone(val id: String) : MacMessage
    data class Screens(val count: Int, val current: Int) : MacMessage
    data class PeekyLayout(val state: String) : MacMessage
    data class CommandStatus(val kind: Kind, val ok: Boolean, val message: String) : MacMessage {
        enum class Kind { SAVE_PHOTO, PEEKY_CAPTURE, SCREENSHOT, CLAUDE_PASTE, SHOPIFY }
    }
    /** Any other non-empty line (STOP, GMAIL_UNREAD ..., DOC_STATE ..., and so on), untouched apart from trimming. */
    data class Other(val line: String) : MacMessage
}

/** Parses one line from the Mac. Returns null for an empty line or a recognised-but-malformed line. */
fun parseMacMessage(rawLine: String): MacMessage? {
    val line = rawLine.trim()
    if (line.isEmpty()) return null

    // Check prefixes in the specified order

    if (line.startsWith("SHOPIFY_STATUS ")) {
        val rest = line.substring("SHOPIFY_STATUS ".length)
        val parts = rest.split("\t", limit = 2)
        if (parts.size == 2 && parts[0].isNotEmpty() && parts[1].isNotEmpty()) {
            return MacMessage.CommandStatus(MacMessage.CommandStatus.Kind.SHOPIFY, ok = parts[0] == "OK", message = parts[1])
        }
        return null
    }

    if (line.startsWith("SAVE_PHOTO_STATUS ")) {
        val rest = line.substring("SAVE_PHOTO_STATUS ".length)
        val parts = rest.split("\t", limit = 2)
        if (parts.size == 2 && parts[0].isNotEmpty() && parts[1].isNotEmpty()) {
            return MacMessage.CommandStatus(MacMessage.CommandStatus.Kind.SAVE_PHOTO, ok = parts[0] == "OK", message = parts[1])
        }
        return null
    }

    if (line.startsWith("PEEKY_CAPTURE_STATUS ")) {
        val rest = line.substring("PEEKY_CAPTURE_STATUS ".length)
        val parts = rest.split("\t", limit = 2)
        if (parts.size == 2 && parts[0].isNotEmpty() && parts[1].isNotEmpty()) {
            return MacMessage.CommandStatus(MacMessage.CommandStatus.Kind.PEEKY_CAPTURE, ok = parts[0] == "OK", message = parts[1])
        }
        return null
    }

    if (line.startsWith("SCREENSHOT_STATUS ")) {
        val rest = line.substring("SCREENSHOT_STATUS ".length)
        val parts = rest.split("\t", limit = 2)
        if (parts.size == 2 && parts[0].isNotEmpty() && parts[1].isNotEmpty()) {
            return MacMessage.CommandStatus(MacMessage.CommandStatus.Kind.SCREENSHOT, ok = parts[0] == "OK", message = parts[1])
        }
        return null
    }

    if (line.startsWith("CLAUDE_PASTE_STATUS ")) {
        val rest = line.substring("CLAUDE_PASTE_STATUS ".length)
        val parts = rest.split("\t", limit = 2)
        if (parts.size == 2 && parts[0].isNotEmpty() && parts[1].isNotEmpty()) {
            return MacMessage.CommandStatus(MacMessage.CommandStatus.Kind.CLAUDE_PASTE, ok = parts[0] == "OK", message = parts[1])
        }
        return null
    }

    if (line.startsWith("SCREENS ")) {
        val rest = line.substring("SCREENS ".length)
        val nums = rest.split(" ").mapNotNull { it.toIntOrNull() }
        if (nums.size == 2) {
            return MacMessage.Screens(maxOf(1, nums[0]), nums[1])
        }
        return null
    }

    if (line.startsWith("PEEKY_LAYOUT ")) {
        val rest = line.substring("PEEKY_LAYOUT ".length)
        return MacMessage.PeekyLayout(rest)
    }

    if (line.startsWith("STATUS_QUIET ")) {
        val rest = line.substring("STATUS_QUIET ".length)
        return MacMessage.Status(rest, spoken = false)
    }

    if (line.startsWith("STATUS ")) {
        val rest = line.substring("STATUS ".length)
        return MacMessage.Status(rest, spoken = true)
    }

    if (line.startsWith("READ ")) {
        val rest = line.substring("READ ".length)
        return MacMessage.Status(rest, spoken = true)
    }

    if (line.startsWith("CONFIRM_DONE ")) {
        val rest = line.substring("CONFIRM_DONE ".length)
        val id = rest.split("\t").firstOrNull { it.isNotEmpty() } ?: ""
        return MacMessage.ConfirmDone(id)
    }

    if (line.startsWith("CONFIRM ")) {
        val rest = line.substring("CONFIRM ".length)
        val parts = rest.split("\t").map { it.replace("\u2028", "\n") }
        if (parts.size < 2) return null
        
        val sendTo: String?
        val runIn: String?
        
        if (parts.size >= 4 && parts[2] == "SEND") {
            sendTo = parts[3]
            runIn = null
        } else if (parts.size >= 4 && parts[2] == "RUN") {
            sendTo = null
            runIn = parts[3]
        } else {
            sendTo = null
            runIn = null
        }
        
        return MacMessage.Confirm(parts[0], parts[1], sendTo, runIn)
    }

    if (line.startsWith("CHOOSE_DONE ")) {
        val rest = line.substring("CHOOSE_DONE ".length)
        return MacMessage.ChooseDone(rest.trim())
    }

    if (line.startsWith("CHOOSE ")) {
        val rest = line.substring("CHOOSE ".length)
        val parts = rest.split("\t", limit = 3)
        if (parts.size != 3) return null
        val options = parts[2].split("|").filter { it.isNotEmpty() }
        return MacMessage.Choose(parts[0], parts[1], options)
    }

    return MacMessage.Other(line)
}
