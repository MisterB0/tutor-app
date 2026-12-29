package com.misterb0.tutor

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import android.speech.RecognitionListener
import android.speech.RecognitionSupport
import android.speech.RecognitionSupportCallback
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import io.flutter.plugin.common.MethodChannel
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.concurrent.thread
import kotlin.math.abs
import kotlin.math.sqrt

/**
 * One spoken sentence turned into text, for repeating words aloud. Uses the on-device recognizer
 * where the phone has one, so nothing is sent anywhere.
 *
 * With Google's on-device recognizer the app records by itself and hands over the finished clip.
 * Listening live, that recognizer gives up after five seconds, misses the first moment and often
 * hears nothing in a single short syllable. A clip can be ended by a tap and tried again.
 */
class SpeechInput(private val activity: Activity) {
    private var recognizer: SpeechRecognizer? = null
    private val downloads = mutableMapOf<String, SpeechRecognizer>()
    private var result: MethodChannel.Result? = null
    private var language = ""
    private val main = Handler(Looper.getMainLooper())
    private var recording: Recording? = null
    private val giveUp = Runnable { fail("nothing") }
    private var second: Runnable? = null

    private fun retry(clip: ShortArray) = Runnable { recognize(clip, null) }.also { second = it }

    /** The clip being recorded. [done] ends it, [dropped] throws it away. */
    private class Recording {
        @Volatile var done = false
        @Volatile var dropped = false
    }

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

    /** The learner is done speaking: work with what was heard so far. */
    fun finish() {
        recording?.let { it.done = true } ?: recognizer?.stopListening()
    }

    /** Also closes the microphone when the learner leaves in the middle. */
    fun cancel() {
        main.removeCallbacks(giveUp)
        second?.let(main::removeCallbacks)
        recording?.dropped = true
        recording = null
        recognizer?.destroy()
        recognizer = null
        result?.success(emptyList<String>())
        result = null
    }

    private fun start() {
        val onDevice = Build.VERSION.SDK_INT >= 31 && SpeechRecognizer.isOnDeviceRecognitionAvailable(activity)
        if (!onDevice && !SpeechRecognizer.isRecognitionAvailable(activity)) return fail("unavailable")
        if (onDevice && takesClips() && record()) return
        val speech = if (onDevice && Build.VERSION.SDK_INT >= 31) {
            SpeechRecognizer.createOnDeviceSpeechRecognizer(activity)
        } else {
            SpeechRecognizer.createSpeechRecognizer(activity)
        }
        recognizer = speech
        main.postDelayed(giveUp, MAX_LIVE_MS)
        speech.setRecognitionListener(Heard { heard, error ->
            if (error == null) succeed(heard) else fail(error)
        })
        speech.startListening(request(language).options())
    }

    private fun Intent.options() = putExtra(RecognizerIntent.EXTRA_PREFER_OFFLINE, true)
        .putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 5)
        // Google's on-device recognizer puts the text only here and leaves the final result empty.
        .putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)

    /** Other makers' recognizers may ignore a clip and open the microphone themselves. */
    private fun takesClips(): Boolean {
        if (Build.VERSION.SDK_INT < 33) return false
        val system = android.content.res.Resources.getSystem()
        val id = system.getIdentifier("config_defaultOnDeviceSpeechRecognitionService", "string", "android")
        return id != 0 && system.getString(id).startsWith("com.google.android.")
    }

    /** Records until [finish], a pause after speech, or the time limit. False without a microphone. */
    @android.annotation.SuppressLint("MissingPermission")
    private fun record(): Boolean {
        val size = maxOf(
            AudioRecord.getMinBufferSize(RATE, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT),
            RATE,
        )
        val microphone = runCatching {
            AudioRecord(
                MediaRecorder.AudioSource.VOICE_RECOGNITION, RATE,
                AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT, size,
            )
        }.getOrNull() ?: return false
        if (microphone.state != AudioRecord.STATE_INITIALIZED || runCatching { microphone.startRecording() }.isFailure) {
            microphone.release()
            return false
        }
        val current = Recording().also { recording = it }
        thread(name = "speech") {
            val clip = SpeechClip(RATE)
            val block = ShortArray(RATE / 50)
            try {
                while (!current.done && !current.dropped && !clip.isOver) {
                    val read = microphone.read(block, 0, block.size)
                    if (read <= 0) break
                    clip.add(block, read)
                }
            } finally {
                runCatching { microphone.stop() }
                microphone.release()
            }
            main.post {
                if (current.dropped) return@post
                recording = null
                note("${clip.millis} ms recorded, peak ${clip.peak}, speech ${clip.hasSpeech}, ended by ${if (current.done) "tap" else "itself"}")
                recognize(clip.once(), clip.twice())
            }
        }
        return true
    }

    /** Tries [clip], and [again] when nothing was recognized in it. */
    internal fun recognize(clip: ShortArray, again: ShortArray?) {
        if (Build.VERSION.SDK_INT < 33) return fail("unavailable")
        val (source, target) = ParcelFileDescriptor.createPipe()
        thread(name = "speech clip") {
            // Fails when the recognizer stops reading early, which is fine.
            runCatching {
                ParcelFileDescriptor.AutoCloseOutputStream(target).use { it.write(clip.toBytes()) }
            }
        }
        val speech = SpeechRecognizer.createOnDeviceSpeechRecognizer(activity)
        recognizer = speech
        main.postDelayed(giveUp, MAX_CLIP_MS)
        speech.setRecognitionListener(Heard { heard, error ->
            main.removeCallbacks(giveUp)
            runCatching { source.close() }
            note("${if (again != null) "first" else "second"} try: ${heard.size} guesses, ${error ?: "ok"}")
            if (recognizer !== speech) return@Heard
            speech.destroy()
            recognizer = null
            when {
                heard.isNotEmpty() -> succeed(if (again == null) heard.map(::halved) else heard)
                // 11: the service is still closing the session before.
                error != null && error != "nothing" && error != "error 11" -> fail(error)
                again != null -> main.postDelayed(retry(again), 400)
                else -> fail("nothing")
            }
        })
        speech.startListening(
            request(language).options()
                .putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE, source)
                .putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE_CHANNEL_COUNT, 1)
                .putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE_ENCODING, AudioFormat.ENCODING_PCM_16BIT)
                .putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE_SAMPLING_RATE, RATE)
        )
    }

    private fun ShortArray.toBytes(): ByteArray {
        val bytes = ByteBuffer.allocate(size * 2).order(ByteOrder.LITTLE_ENDIAN)
        bytes.asShortBuffer().put(this)
        return bytes.array()
    }

    /** What the doubled clip said once: "a b a b" is "a b". */
    private fun halved(text: String): String {
        val words = text.split(" ").filter { it.isNotEmpty() }
        if (words.toSet().size == 1) return words.first()
        val half = words.size / 2
        return if (words.size % 2 == 0 && words.take(half) == words.drop(half)) words.take(half).joinToString(" ") else text
    }

    /** Collects the guesses of one session and reports them once, with an error code or null. */
    private class Heard(private val done: (List<String>, String?) -> Unit) : RecognitionListener {
        // One list of guesses for every stretch of speech.
        private val parts = mutableListOf<List<String>>()
        private var fresh = true
        private var reported = false

        private fun report(final: List<String>, error: String?) {
            if (reported) return
            reported = true
            val heard = final.ifEmpty {
                if (parts.size == 1) parts.first() else listOf(parts.joinToString(" ") { it.first() }).filter { it.isNotBlank() }
            }
            done(heard, if (heard.isEmpty()) error else null)
        }

        private fun texts(bundle: Bundle?) =
            bundle?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION).orEmpty().filter { it.isNotBlank() }

        override fun onPartialResults(partialResults: Bundle?) {
            val texts = texts(partialResults)
            if (texts.isEmpty()) return
            if (fresh || parts.isEmpty()) parts += texts else parts[parts.lastIndex] = texts
            fresh = false
        }

        override fun onBeginningOfSpeech() {
            fresh = true
        }

        override fun onResults(results: Bundle?) = report(texts(results), null)

        override fun onError(error: Int) = report(
            emptyList(),
            when (error) {
                SpeechRecognizer.ERROR_NO_MATCH, SpeechRecognizer.ERROR_SPEECH_TIMEOUT -> "nothing"
                SpeechRecognizer.ERROR_NETWORK, SpeechRecognizer.ERROR_NETWORK_TIMEOUT -> "network"
                SpeechRecognizer.ERROR_INSUFFICIENT_PERMISSIONS -> "denied"
                // 12 and 13: the language is unsupported or not downloaded yet (API 31).
                12, 13 -> "language"
                else -> "error $error"
            },
        )

        override fun onReadyForSpeech(params: Bundle?) {}
        override fun onRmsChanged(rmsdB: Float) {}
        override fun onBufferReceived(buffer: ByteArray?) {}
        override fun onEndOfSpeech() {}
        override fun onEvent(eventType: Int, params: Bundle?) {}
    }

    /** For the exported log. Never what was said. */
    private fun note(line: String) = CrashLog.add(activity, "Speech $language: $line")

    private fun succeed(heard: List<String>) {
        val pending = result
        result = null
        cancel()
        pending?.success(ArrayList(heard))
    }

    private fun fail(code: String) {
        val pending = result
        result = null
        cancel()
        pending?.error(code, null, null)
    }

    companion object {
        const val PERMISSION = 845
        private const val RATE = 16_000
        private const val MAX_LIVE_MS = 15_000L
        private const val MAX_CLIP_MS = 8_000L
    }
}

/** A recording that knows where the speech in it is. */
internal class SpeechClip(private val rate: Int) {
    private val blocks = mutableListOf<ShortArray>()
    private var samples = 0
    private var floor = Double.MAX_VALUE
    private var loud = 0
    private var first = -1
    private var last = -1
    var peak = 0
        private set

    val millis get() = samples * 1000L / rate
    val hasSpeech get() = first >= 0

    /** A pause after speech, no speech at all, or too long. */
    val isOver: Boolean
        get() {
            val quiet = (samples - maxOf(last, 0)) * 1000L / rate
            return if (hasSpeech) quiet > 1800 || millis > 12_000 else millis > 7000
        }

    fun add(block: ShortArray, count: Int) {
        val part = block.copyOf(count)
        var sum = 0.0
        for (value in part) {
            sum += value.toDouble() * value
            peak = maxOf(peak, abs(value.toInt()))
        }
        val level = sqrt(sum / count)
        // The first moments are often silent zeros, so the floor has a lower limit.
        floor = minOf(floor * 1.005, maxOf(level, 20.0))
        loud = if (level > floor * 3.5) loud + 1 else 0
        // Three blocks are 60 ms: longer than a click.
        if (loud >= 3) {
            if (first < 0) first = samples - 2 * count
            last = samples + count
        }
        blocks += part
        samples += count
    }

    private fun speech(): ShortArray {
        val all = ShortArray(samples)
        var at = 0
        for (block in blocks) {
            block.copyInto(all, at)
            at += block.size
        }
        if (!hasSpeech) return louder(all)
        val margin = rate * 3 / 10
        return louder(all.copyOfRange(maxOf(0, first - margin), minOf(samples, last + margin)))
    }

    private fun louder(clip: ShortArray): ShortArray {
        val top = clip.maxOfOrNull { abs(it.toInt()) } ?: 0
        if (top == 0) return clip
        val gain = (12_000.0 / top).coerceIn(1.0, 20.0)
        return ShortArray(clip.size) { (clip[it] * gain).toInt().toShort() }
    }

    private fun quiet(ms: Int) = ShortArray(rate / 1000 * ms)

    fun once() = quiet(500) + speech() + quiet(1500)

    /** Single syllables are often only recognized when they come twice. */
    fun twice() = speech().let { quiet(300) + it + quiet(300) + it + quiet(1500) }
}
