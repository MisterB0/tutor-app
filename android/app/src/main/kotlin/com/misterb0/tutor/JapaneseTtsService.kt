package com.misterb0.tutor

import android.content.Context
import android.provider.Settings
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import android.util.Log
import java.util.Locale

/** Lightweight wrapper for Android's built-in on-device Japanese Text-To-Speech engine. */
class JapaneseTtsService(context: Context) : TextToSpeech.OnInitListener {

    private val resolver = context.applicationContext.contentResolver

    private var tts: TextToSpeech? = TextToSpeech(context.applicationContext, this)
    private var isInitialized = false
    private var isJapaneseAvailable = false

    override fun onInit(status: Int) {
        if (status == TextToSpeech.SUCCESS) {
            val localTts = tts
            if (localTts != null) {
                val langResult = localTts.setLanguage(Locale.JAPANESE)
                isJapaneseAvailable = langResult != TextToSpeech.LANG_MISSING_DATA &&
                        langResult != TextToSpeech.LANG_NOT_SUPPORTED
                isInitialized = true
                Log.i("TutorTTS", "Japanese TTS initialized. Language support available: $isJapaneseAvailable")
            }
        } else {
            Log.w("TutorTTS", "TextToSpeech initialization failed with status: $status")
        }
    }

    fun isAvailable(): Boolean = isInitialized && isJapaneseAvailable

    fun speak(
        text: String,
        slow: Boolean = false,
        languageTag: String = "ja-JP",
        onStart: (() -> Unit)? = null,
        onDone: (() -> Unit)? = null,
        onError: ((String) -> Unit)? = null,
    ) {
        val localTts = tts
        if (localTts == null || !isInitialized) {
            onError?.invoke("TTS engine is not initialized.")
            return
        }

        if (languageTag != "ja-JP") {
            val result = localTts.setLanguage(Locale.forLanguageTag(languageTag))
            if (result == TextToSpeech.LANG_MISSING_DATA || result == TextToSpeech.LANG_NOT_SUPPORTED) {
                onError?.invoke("No voice for $languageTag is installed on this device.")
                return
            }
            // The next Japanese text has to set the voice again.
            isJapaneseAvailable = false
        } else if (!isJapaneseAvailable) {
            val langResult = localTts.setLanguage(Locale.JAPANESE)
            isJapaneseAvailable = langResult != TextToSpeech.LANG_MISSING_DATA &&
                    langResult != TextToSpeech.LANG_NOT_SUPPORTED
            if (!isJapaneseAvailable) {
                onError?.invoke("Japanese voice support is not installed or available on this device.")
                return
            }
        }

        val utteranceId = "tutor_tts_${System.currentTimeMillis()}"
        localTts.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
            override fun onStart(utteranceId: String?) {
                onStart?.invoke()
            }

            override fun onDone(utteranceId: String?) {
                onDone?.invoke()
            }

            @Deprecated("Deprecated in Java API")
            override fun onError(utteranceId: String?) {
                onError?.invoke("TTS utterance error.")
            }

            override fun onError(utteranceId: String?, errorCode: Int) {
                onError?.invoke("TTS utterance error code: $errorCode")
            }
        })

        // Relative to the speed the user set for speech on the phone.
        val userRate = Settings.Secure.getInt(resolver, Settings.Secure.TTS_DEFAULT_RATE, 100) / 100f
        localTts.setSpeechRate(if (slow) userRate * 0.55f else userRate)

        localTts.speak(text, TextToSpeech.QUEUE_FLUSH, null, utteranceId)
    }

    fun stop() {
        tts?.stop()
    }

    fun shutdown() {
        try {
            tts?.stop()
            tts?.shutdown()
            tts = null
            isInitialized = false
        } catch (e: Throwable) {
            Log.w("TutorTTS", "Error shutting down TTS service", e)
        }
    }
}
