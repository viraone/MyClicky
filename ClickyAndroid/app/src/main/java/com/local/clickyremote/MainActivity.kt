package com.local.clickyremote

import android.app.Application
import android.content.Context
import android.os.Bundle
import android.speech.tts.TextToSpeech
import android.view.WindowManager
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.viewModels
import androidx.lifecycle.AndroidViewModel

/** Owns the link to the Mac so it survives the screen turning. */
class RemoteViewModel(app: Application) : AndroidViewModel(app) {
    val client = ClickyClient(NsdMacFinder(app))

    @Volatile private var ttsReady = false
    private val tts = TextToSpeech(app) { status -> ttsReady = status == TextToSpeech.SUCCESS }

    init {
        // The Mac's STATUS, READ and prompt lines are read aloud, as on the iPhone remote.
        client.speak = { text ->
            if (ttsReady && text.isNotEmpty()) tts.speak(text, TextToSpeech.QUEUE_ADD, null, "peeky")
        }
        client.start()
    }

    override fun onCleared() {
        client.stop()
        tts.shutdown()
    }
}

class MainActivity : ComponentActivity() {
    private val vm: RemoteViewModel by viewModels()
    private var startedOnce = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // A remote control should not go to sleep while it is on the desk.
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        setContent {
            RemoteScreen(vm.client, getSharedPreferences("peeky", Context.MODE_PRIVATE))
        }
    }

    /** Coming back to the front: start the link afresh, as the iPhone remote does. */
    override fun onStart() {
        super.onStart()
        if (startedOnce) vm.client.resume()
        startedOnce = true
    }
}
