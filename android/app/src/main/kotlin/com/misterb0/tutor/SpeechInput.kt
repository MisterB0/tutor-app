package com.misterb0.tutor

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.speech.RecognitionListener
import android.speech.RecognitionSupport
import android.speech.RecognitionSupportCallback
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import io.flutter.plugin.common.MethodChannel

/**
 * One spoken sentence turned into text, for repeating words aloud. Uses the on-device recognizer
 * where the phone has one, so nothing is sent anywhere.
 */
class SpeechInput(private val activity: Activity) {
    private var recognizer: SpeechRecognizer? = null
    private val downloads = mutableMapOf<String, SpeechRecognizer>()
    private var result: MethodChannel.Result? = null
    private var language = ""

    /** Answers [result] with what was heard, or an error code the app explains. */
    fun listen(languageTag: String, result: MethodChannel.Result) {
        cancel()
        this.result = result
        language = languageTag
        if (activity.checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED) {
            start()
        } else {
            activity.requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), PERMISSION)
        }
    }

    /**
     * Whether the offline pack of [languageTag] is there: "installed", "pending", "missing",
     * "unsupported", or "unknown" before Android 13 and on phones that do not say.
     */
    fun status(languageTag: String, result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < 33 || !SpeechRecognizer.isOnDeviceRecognitionAvailable(activity)) {
            return result.success("unknown")
        }
        // Its own recognizer, so asking does not stop one that is listening.
        val probe = SpeechRecognizer.createOnDeviceSpeechRecognizer(activity)
        var answered = false
        fun answer(status: String) {
            if (answered) return
            answered = true
            probe.destroy()
            result.success(status)
        }
        probe.checkRecognitionSupport(
            request(languageTag),
            activity.mainExecutor,
            object : RecognitionSupportCallback {
                override fun onSupportResult(support: RecognitionSupport) {
                    fun List<String>.hasTag() = any { it.equals(languageTag, ignoreCase = true) }
                    answer(
                        when {
                            support.installedOnDeviceLanguages.hasTag() -> "installed"
                            support.pendingOnDeviceLanguages.hasTag() -> "pending"
                            support.supportedOnDeviceLanguages.hasTag() -> "missing"
                            else -> "unsupported"
                        }
                    )
                }

                override fun onError(error: Int) = answer("unknown")
            },
        )
    }

    /**
     * Asks Android for the offline pack of [languageTag]; the system confirms with the learner.
     * False before Android 13, which cannot be asked from an app.
     */
    fun download(languageTag: String): Boolean {
        if (Build.VERSION.SDK_INT < 33 || !SpeechRecognizer.isOnDeviceRecognitionAvailable(activity)) return false
        // One per language and kept: destroying it at once could drop the request.
        downloads.remove(languageTag)?.destroy()
        downloads[languageTag] = SpeechRecognizer.createOnDeviceSpeechRecognizer(activity).also {
            it.triggerModelDownload(request(languageTag))
        }
        return true
    }

    private fun request(languageTag: String) = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
        .putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
        .putExtra(RecognizerIntent.EXTRA_LANGUAGE, languageTag)

    fun onPermissionResult(granted: Boolean) {
        if (result == null) return
        if (granted) start() else fail("denied")
    }

    fun cancel() {
        recognizer?.destroy()
        recognizer = null
        result?.success(emptyList<String>())
        result = null
    }

    private fun start() {
        val onDevice = Build.VERSION.SDK_INT >= 31 && SpeechRecognizer.isOnDeviceRecognitionAvailable(activity)
        if (!onDevice && !SpeechRecognizer.isRecognitionAvailable(activity)) return fail("unavailable")
        val speech = if (onDevice && Build.VERSION.SDK_INT >= 31) {
            SpeechRecognizer.createOnDeviceSpeechRecognizer(activity)
        } else {
            SpeechRecognizer.createSpeechRecognizer(activity)
        }
        recognizer = speech
        speech.setRecognitionListener(object : RecognitionListener {
            override fun onResults(results: Bundle?) {
                val heard = results?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION).orEmpty()
                result?.success(ArrayList(heard))
                result = null
                cancel()
            }

            override fun onError(error: Int) = fail(
                when (error) {
                    SpeechRecognizer.ERROR_NO_MATCH, SpeechRecognizer.ERROR_SPEECH_TIMEOUT -> "nothing"
                    SpeechRecognizer.ERROR_NETWORK, SpeechRecognizer.ERROR_NETWORK_TIMEOUT -> "network"
                    SpeechRecognizer.ERROR_INSUFFICIENT_PERMISSIONS -> "denied"
                    // 12 and 13: the language is unsupported or not downloaded yet (API 31).
                    12, 13 -> "language"
                    else -> "error $error"
                }
            )

            override fun onReadyForSpeech(params: Bundle?) {}
            override fun onBeginningOfSpeech() {}
            override fun onRmsChanged(rmsdB: Float) {}
            override fun onBufferReceived(buffer: ByteArray?) {}
            override fun onEndOfSpeech() {}
            override fun onPartialResults(partialResults: Bundle?) {}
            override fun onEvent(eventType: Int, params: Bundle?) {}
        })
        speech.startListening(
            request(language)
                .putExtra(RecognizerIntent.EXTRA_PREFER_OFFLINE, true)
                .putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 5)
        )
    }

    private fun fail(code: String) {
        val pending = result
        result = null
        cancel()
        pending?.error(code, null, null)
    }

    companion object {
        const val PERMISSION = 845
    }
}
