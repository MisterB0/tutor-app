package com.misterb0.tutor

import android.app.ActivityManager
import android.app.ApplicationExitInfo
import android.content.Context
import android.os.Build
import android.os.StatFs
import android.util.Log
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * The log the learner can export after a crash. Never write keys into it, and
 * prompts or answers only into [PATH], the record of the start chat. Native crashes leave no Java exception, so the report also asks
 * Android why earlier processes ended and includes the app's own logcat.
 */
object CrashLog {
    private const val MAX_BYTES = 200_000
    const val PATH = "pathlog.txt"
    private var installed = false

    private fun file(context: Context, name: String = "applog.txt") = File(context.filesDir, name)

    private fun time(millis: Long) =
        SimpleDateFormat("yyyy-MM-dd HH:mm:ss.SSS", Locale.US).format(Date(millis))

    /** Written at once, so the line survives a crash right after it. */
    @Synchronized
    fun add(context: Context, line: String, name: String = "applog.txt") {
        runCatching {
            val log = file(context, name)
            if (log.length() > MAX_BYTES) log.writeText(log.readText().takeLast(MAX_BYTES / 2))
            log.appendText("${time(System.currentTimeMillis())} ${line.take(12_000)}\n")
        }
    }

    fun install(context: Context) {
        if (installed) return
        installed = true
        val app = context.applicationContext
        val previous = Thread.getDefaultUncaughtExceptionHandler()
        Thread.setDefaultUncaughtExceptionHandler { thread, error ->
            add(app, "CRASH in ${thread.name}: ${Log.getStackTraceString(error)}")
            previous?.uncaughtException(thread, error)
        }
        add(app, "App started")
    }

    fun report(context: Context): String = buildString {
        val version = runCatching {
            context.packageManager.getPackageInfo(context.packageName, 0).versionName
        }.getOrNull()
        val manager = context.getSystemService(ActivityManager::class.java)
        val memory = ActivityManager.MemoryInfo().also(manager::getMemoryInfo)
        val mb = 1024L * 1024
        appendLine("Tutor $version, ${time(System.currentTimeMillis())}")
        appendLine("${Build.MANUFACTURER} ${Build.MODEL}, Android ${Build.VERSION.RELEASE} (API ${Build.VERSION.SDK_INT})")
        if (Build.VERSION.SDK_INT >= 31) appendLine("Chip: ${Build.SOC_MANUFACTURER} ${Build.SOC_MODEL}")
        appendLine("RAM: ${memory.availMem / mb} of ${memory.totalMem / mb} MB free")
        appendLine("Storage: ${StatFs(context.filesDir.path).availableBytes / mb} MB free")
        ModelStorage.dir(context).listFiles()?.forEach { appendLine("Model file: ${it.name}, ${it.length() / mb} MB") }

        appendLine("\n=== Start chat and path ===")
        appendLine(runCatching { file(context, PATH).readText() }.getOrDefault("empty"))

        appendLine("\n=== Why the app ended before ===")
        if (Build.VERSION.SDK_INT >= 30) {
            for (exit in manager.getHistoricalProcessExitReasons(context.packageName, 0, 8)) {
                appendLine("${time(exit.timestamp)} ${reason(exit.reason)} status=${exit.status} " +
                    "rss=${exit.rss / 1024}MB importance=${exit.importance} ${exit.description.orEmpty()}")
                appendLine(trace(exit))
            }
        } else {
            appendLine("Not available before Android 11.")
        }

        appendLine("\n=== App log ===")
        appendLine(runCatching { file(context).readText() }.getOrDefault("empty"))

        appendLine("\n=== Logcat ===")
        appendLine(
            runCatching {
                ProcessBuilder("logcat", "-d", "-v", "threadtime", "-t", "3000")
                    .redirectErrorStream(true).start()
                    .inputStream.bufferedReader().use { it.readText() }.takeLast(400_000)
            }.getOrElse { "Not readable: ${it.message}" },
        )
    }.replace(Regex("(sk-[A-Za-z0-9_-]{8,}|AIza[A-Za-z0-9_-]{20,}|Bearer [A-Za-z0-9._-]{8,}|([?&]key=)[^&\\s]+)"), "[hidden]")

    private fun reason(code: Int) = when (code) {
        1 -> "EXIT_SELF"
        2 -> "SIGNALED"
        3 -> "LOW_MEMORY"
        4 -> "CRASH"
        5 -> "NATIVE_CRASH"
        6 -> "ANR"
        9 -> "EXCESSIVE_RESOURCES"
        10 -> "USER_REQUESTED"
        else -> "REASON_$code"
    }

    /** ANR traces are text. Native tombstones are protobuf: keep the readable parts. */
    private fun trace(exit: ApplicationExitInfo): String {
        if (Build.VERSION.SDK_INT < 30) return ""
        if (exit.reason != ApplicationExitInfo.REASON_ANR && exit.reason != ApplicationExitInfo.REASON_CRASH_NATIVE) return ""
        return runCatching {
            exit.traceInputStream?.use { input ->
                val text = input.readBytes().toString(Charsets.ISO_8859_1)
                if (exit.reason == ApplicationExitInfo.REASON_ANR) {
                    text.take(20_000)
                } else {
                    Regex("[\\x20-\\x7e]{4,}").findAll(text).map { it.value }.joinToString("\n").take(20_000)
                }
            }.orEmpty()
        }.getOrDefault("")
    }
}
