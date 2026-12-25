package com.misterb0.tutor

import android.app.ActivityManager
import android.content.ContentValues
import android.content.Context
import android.net.Uri
import android.os.Build
import android.os.Debug
import android.os.Environment
import android.os.PowerManager
import android.os.SystemClock
import android.provider.MediaStore
import com.google.ai.edge.litertlm.Content
import com.google.ai.edge.litertlm.Contents
import com.google.ai.edge.litertlm.Conversation
import com.google.ai.edge.litertlm.ConversationConfig
import com.google.ai.edge.litertlm.Engine
import com.google.ai.edge.litertlm.ExperimentalApi
import com.google.ai.edge.litertlm.ExperimentalFlags
import com.google.ai.edge.litertlm.ToolProvider
import kotlinx.coroutines.ensureActive
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import kotlin.coroutines.coroutineContext

/**
 * Runs fixed prompts with each backend, with and without speculative decoding, and writes the
 * measurements to a JSON file. The file is rewritten after every step, so a native crash in one
 * setting still leaves the earlier results.
 */
@OptIn(ExperimentalApi::class)
class ModelTest(
    private val context: Context,
    private val modelFile: File,
    private val systemPrompt: String,
    private val tools: List<ToolProvider>,
    private val appSetting: String,
    private val onProgress: (done: Int, total: Int, label: String) -> Unit,
) {
    private data class Setting(val backend: String, val mtp: Boolean, val vision: Boolean = true)

    /** The conversation that is generating, so a cancel can stop the native work. */
    @Volatile
    var running: Conversation? = null
        private set

    private val name = "tutor-model-test-${modelFile.nameWithoutExtension}-" +
        SimpleDateFormat("yyyyMMdd-HHmm", Locale.US).format(Date()) + ".json"
    private var uri: Uri? = null
    private val report = JSONObject()

    val location: String
        get() = if (Build.VERSION.SDK_INT >= 29) "Download/$name" else File(context.getExternalFilesDir(null), name).path

    val json: String
        get() = report.toString(2)

    suspend fun run(): JSONArray {
        val results = JSONArray()
        report.put("status", "running")
            .put("appVersion", context.packageManager.getPackageInfo(context.packageName, 0).versionName)
            .put("litertlm", "0.21.0")
            .put("appSetting", appSetting)
            .put("device", device())
            .put("model", JSONObject().put("file", modelFile.name).put("bytes", modelFile.length()))
            .put("thermalStatusStart", thermal())
            .put("results", results)
        // Speculative decoding last: if it crashes natively, the plain results are already saved.
        val settings = listOf(
            Setting("GPU", mtp = false),
            Setting("CPU", mtp = false),
            Setting("GPU", mtp = true),
            Setting("GPU", mtp = true, vision = false),
            Setting("CPU", mtp = true),
        )
        val total = settings.size * PROMPTS.size
        var done = 0
        clearCache(context)
        report.put("freeStorageMb", context.cacheDir.usableSpace / (1024 * 1024))
        val benchmarkBefore = ExperimentalFlags.enableBenchmark
        ExperimentalFlags.enableBenchmark = true
        try {
            for ((backend, mtp, vision) in settings) {
                coroutineContext.ensureActive()
                val label = backend + (if (mtp) " + MTP" else "") + (if (vision) "" else ", no vision")
                val entry = JSONObject().put("setting", label).put("backend", backend).put("mtp", mtp).put("vision", vision)
                val runs = JSONArray()
                results.put(entry.put("runs", runs))
                onProgress(done, total, label)
                save()
                var engine: Engine? = null
                try {
                    if (backend == "CPU") requireCpuSpace(context, modelFile)
                    val started = SystemClock.elapsedRealtime()
                    engine = EngineLoader.create(
                        context, modelFile, backend, mtp, testCache(context).apply { mkdirs() }, vision,
                    )
                    engine.initialize()
                    entry.put("loadMs", SystemClock.elapsedRealtime() - started)
                    // The first answer pays one-time setup costs, so it is not measured.
                    answer(engine, "Say hello in Japanese.")
                    for ((id, prompt) in PROMPTS) {
                        coroutineContext.ensureActive()
                        onProgress(done, total, "$label · $id")
                        runs.put(answer(engine, prompt, id == "tool").put("prompt", id))
                        done++
                        save()
                    }
                } catch (cancelled: kotlinx.coroutines.CancellationException) {
                    throw cancelled
                } catch (error: Throwable) {
                    entry.put("error", error.message ?: error.javaClass.simpleName)
                    done = (results.length()) * PROMPTS.size
                } finally {
                    try { engine?.close() } catch (_: Throwable) {}
                }
                save()
            }
            report.put("status", "done")
        } finally {
            ExperimentalFlags.enableBenchmark = benchmarkBefore
            clearCache(context)
            if (report.optString("status") != "done") report.put("status", "cancelled")
            report.put("thermalStatusEnd", thermal())
            save()
        }
        return results
    }

    /** One answer in a fresh conversation, so nothing is carried over between prompts. */
    private suspend fun answer(engine: Engine, prompt: String, withTools: Boolean = false): JSONObject {
        val conversation = engine.createConversation(
            ConversationConfig(
                systemInstruction = Contents.of(systemPrompt),
                tools = if (withTools) tools else emptyList(),
            ),
        )
        running = conversation
        try {
            val output = StringBuilder()
            val started = SystemClock.elapsedRealtime()
            conversation.sendMessageAsync(prompt).collect { message ->
                message.contents.contents.filterIsInstance<Content.Text>().forEach { output.append(it.text) }
            }
            val result = JSONObject()
                .put("totalMs", SystemClock.elapsedRealtime() - started)
                .put("memoryPssMb", Debug.getPss() / 1024)
                .put("output", output.toString())
                // How much of the answer is Japanese; the questions are English.
                .put("japaneseShare", number(output.count { it in '\u3040'..'\u30ff' || it in '\u4e00'..'\u9fff' }.toDouble() / output.length.coerceAtLeast(1)))
            try {
                val info = conversation.getBenchmarkInfo()
                result.put("timeToFirstTokenSec", number(info.timeToFirstTokenInSecond))
                    .put("prefillTokens", info.lastPrefillTokenCount)
                    .put("prefillTokensPerSec", number(info.lastPrefillTokensPerSecond))
                    .put("decodeTokens", info.lastDecodeTokenCount)
                    .put("decodeTokensPerSec", number(info.lastDecodeTokensPerSecond))
            } catch (error: Exception) {
                result.put("benchmarkError", error.message)
            }
            if (prompt.contains("JSON")) result.put("validJson", isJsonList(output.toString()))
            return result
        } finally {
            running = null
            try { conversation.close() } catch (_: Throwable) {}
        }
    }

    private fun number(value: Double): Any = if (value.isFinite()) Math.round(value * 100) / 100.0 else JSONObject.NULL

    private fun isJsonList(text: String): Boolean = try {
        JSONArray(text.substring(text.indexOf('['), text.lastIndexOf(']') + 1)).length() > 0
    } catch (_: Exception) {
        false
    }

    private fun thermal(): Int =
        if (Build.VERSION.SDK_INT >= 29) context.getSystemService(PowerManager::class.java).currentThermalStatus else -1

    private fun device(): JSONObject {
        val memory = ActivityManager.MemoryInfo()
        context.getSystemService(ActivityManager::class.java).getMemoryInfo(memory)
        return JSONObject()
            .put("manufacturer", Build.MANUFACTURER)
            .put("model", Build.MODEL)
            .put("chip", if (Build.VERSION.SDK_INT >= 31) Build.SOC_MODEL else Build.HARDWARE)
            .put("android", Build.VERSION.RELEASE)
            .put("ramMb", memory.totalMem / (1024 * 1024))
            .put("freeRamMb", memory.availMem / (1024 * 1024))
    }

    private fun save() {
        val bytes = json.toByteArray()
        try {
            if (Build.VERSION.SDK_INT >= 29) {
                val resolver = context.contentResolver
                val target = uri ?: resolver.insert(
                    MediaStore.Downloads.EXTERNAL_CONTENT_URI,
                    ContentValues().apply {
                        put(MediaStore.MediaColumns.DISPLAY_NAME, name)
                        put(MediaStore.MediaColumns.MIME_TYPE, "application/json")
                        put(MediaStore.MediaColumns.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS)
                    },
                )?.also { uri = it } ?: return
                resolver.openOutputStream(target, "wt")?.use { it.write(bytes) }
            } else {
                File(context.getExternalFilesDir(null), name).writeBytes(bytes)
            }
        } catch (error: Exception) {
            android.util.Log.w("Tutor", "Could not write the test report", error)
        }
    }

    companion object {
        private fun testCache(context: Context) = File(context.cacheDir, "model-test")

        /** The test's compiled weights can be gigabytes, so they never outlive a run. */
        fun clearCache(context: Context) {
            testCache(context).deleteRecursively()
        }

        /**
         * On the CPU, LiteRT writes a weight cache about as large as the model. A full storage
         * aborts the whole process natively, so check before.
         */
        fun requireCpuSpace(context: Context, model: File) {
            val needed = model.length() + 1024L * 1024 * 1024
            val free = context.cacheDir.usableSpace
            check(free >= needed) {
                "Not enough free storage for the CPU: ${needed / 1_000_000_000.0} GB needed, ${free / 1_000_000_000.0} GB free."
            }
        }

        // The chat adds this to every message (chat_language.dart).
        private const val REMINDER =
            "\n\n(Teach me only Japanese. Reply in the language of my own sentences in this chat, not in Japanese. Talk to me like a friend, with the informal \"you\".)"
        private const val LONG =
            "Explain the difference between the particles は and が to a beginner, with examples. About 250 words."
        private val PROMPTS = listOf(
            "short" to "How do I say \"good morning\" politely in Japanese?$REMINDER",
            "long" to "$LONG$REMINDER",
            "cards" to "Make 5 flashcards about food in Japanese. Answer only with a JSON array of objects with the keys \"front\" and \"back\".",
            // Repeated because one answer says little about the language it picks.
            "long2" to "$LONG$REMINDER",
            "long3" to "$LONG$REMINDER",
            "tool" to "Look up 水 in the dictionary and tell me what it means.$REMINDER",
        )
    }
}
