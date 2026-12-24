package com.example.power_remapper_app_new

import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.speech.RecognitionService
import android.service.voice.VoiceInteractionService
import android.service.voice.VoiceInteractionSession
import android.service.voice.VoiceInteractionSessionService
import android.util.Log

/**
 * Makes this app selectable as the default Digital Assistant
 * (Settings → Default apps → Digital assistant app). Selecting
 * "KeyShift" there lets the user set the phone's
 * "press and hold power button" action to this app.
 *
 * onLaunchVoiceAssistFromKeyguard + AssistActivity(showWhenLocked) allow
 * long-press power to work on the lock screen.
 */
class AssistantService : VoiceInteractionService() {
    override fun onLaunchVoiceAssistFromKeyguard() {
        super.onLaunchVoiceAssistFromKeyguard()
        Log.i(TAG, "Assistant launched from keyguard")
        runCatching {
            startActivity(
                Intent(this, AssistActivity::class.java).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_NO_ANIMATION)
                }
            )
        }
    }

    companion object {
        private const val TAG = "AssistantService"
    }
}

class AssistantSessionService : VoiceInteractionSessionService() {
    override fun onNewSession(args: Bundle?): VoiceInteractionSession =
        AssistantSession(this)
}

class AssistantSession(context: Context) : VoiceInteractionSession(context) {

    companion object {
        private const val TAG = "AssistantSession"
    }

    override fun onShow(args: Bundle?, showFlags: Int) {
        super.onShow(args, showFlags)
        Log.i(TAG, "Assistant session shown")
        // Route through AssistActivity (showWhenLocked) so keyguard
        // dismissal can be requested for UI actions. startVoiceActivity
        // is the sanctioned way for an assistant session to start an
        // activity from the background / keyguard.
        val intent = Intent(context, AssistActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_NO_ANIMATION)
        }
        runCatching { startVoiceActivity(intent) }
            .onFailure { runCatching { context.startActivity(intent) } }
        hide()
    }
}

class AssistantRecognitionService : RecognitionService() {
    override fun onStartListening(intent: Intent, callback: Callback) = Unit
    override fun onStopListening(callback: Callback) = Unit
    override fun onCancel(callback: Callback) = Unit
}
