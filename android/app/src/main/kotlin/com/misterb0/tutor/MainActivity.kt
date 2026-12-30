package com.misterb0.tutor

import org.json.JSONArray
import org.json.JSONObject
import android.media.SoundPool
import android.media.AudioAttributes
import android.provider.Settings
import kotlin.concurrent.thread
import android.Manifest
import android.app.ActivityManager
import android.content.ComponentName
import kotlinx.coroutines.CancellationException
import android.view.WindowManager
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.media.ExifInterface
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.Uri
import android.os.BatteryManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.provider.OpenableColumns
import com.google.ai.edge.litertlm.Backend
import com.google.ai.edge.litertlm.Conversation
import com.google.ai.edge.litertlm.Content
import com.google.ai.edge.litertlm.Contents
import com.google.ai.edge.litertlm.ConversationConfig
import com.google.ai.edge.litertlm.Engine
import com.google.ai.edge.litertlm.EngineConfig
import com.google.ai.edge.litertlm.SamplerConfig
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.catch
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import com.google.ai.edge.litertlm.tool

class MainActivity : FlutterActivity() {
    private val mainHandler = Handler(Looper.getMainLooper())
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private val methodName = "app.tutor/local_models"
    private val attachmentChannelName = "app.tutor/attachments"
    private val downloadEventName = "app.tutor/local_models/download_events"
    private val generationEventName = "app.tutor/local_models/generation_events"
    private val pickImageRequest = 9112
    private val SAVE_LOG_REQUEST = 842
    private val SAVE_FILE_REQUEST = 843
    private val OPEN_FILE_REQUEST = 844
    private val speech by lazy { SpeechInput(this) }
    private var pendingFileResult: MethodChannel.Result? = null
    private var pendingFilePath: String? = null
    private var pendingPickResult: MethodChannel.Result? = null
    private var pendingLogResult: MethodChannel.Result? = null
    private var downloadSink: EventChannel.EventSink? = null
    private var generationSink: EventChannel.EventSink? = null
    private var generationJob: Job? = null
    private var engine: Engine? = null
    private var conversation: Conversation? = null
    private var loadedModelId: String? = null
    private var engineSetting = ""
    private var customSystemPrompt: String? = null
    private var toolsEnabled = true
    private var ttsService: JapaneseTtsService? = null

    /**
     * Runs [block], which replaces or closes the engine or its conversation. Everything still
     * writing is stopped first: closing them under a running answer crashes the native code.
     */
    private suspend fun <T> replacingEngine(block: () -> T): T = engineMutex.withLock {
        stopGeneration()
        withContext(Dispatchers.IO) { block() }
    }

    private var titleJob: Job? = null
    @Volatile private var titleConversation: Conversation? = null

    private fun cancelTitle() {
        val job = titleJob ?: return
        if (!job.isActive) return
        job.cancel()
        try {
            titleConversation?.cancelProcess()
        } catch (error: Throwable) {
            android.util.Log.w("Tutor", "Could not cancel the title", error)
        }
    }

    /**
     * Cancels a running generation. Cancelling the coroutine only stops listening, so the native
     * process has to be told as well; otherwise it keeps the engine busy for the next prompt.
     */
    private fun cancelGeneration() {
        val job = generationJob ?: return
        if (!job.isActive) return
        job.cancel()
        try {
            conversation?.cancelProcess()
        } catch (error: Throwable) {
            android.util.Log.w("Tutor", "Could not cancel the generation", error)
        }
    }

    /** Cancels a running answer or title and waits until neither uses the engine any more. */
    private suspend fun stopGeneration() {
        cancelGeneration()
        cancelTitle()
        generationJob?.join()
        generationJob = null
        titleJob?.join()
        titleJob = null
    }

    private val modelDirectory: File
        get() = ModelStorage.dir(this)

    /**
     * Some phones keep Flutter apps at 60 Hz even on 90/120 Hz displays. Ask for the highest
     * refresh rate the display offers at its current resolution so animations stay smooth.
     */
    @Suppress("DEPRECATION")
    private fun requestHighestRefreshRate() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return
        try {
            val display = windowManager.defaultDisplay ?: return
            val current = display.mode
            val best = display.supportedModes
                .filter { it.physicalWidth == current.physicalWidth && it.physicalHeight == current.physicalHeight }
                .maxByOrNull { it.refreshRate } ?: return
            val params = window.attributes
            params.preferredDisplayModeId = best.modeId
            params.preferredRefreshRate = best.refreshRate
            window.attributes = params
        } catch (error: Throwable) {
            android.util.Log.w("Tutor", "Could not request a high refresh rate", error)
        }
    }

    /**
     * Switched only when the app is left: changing the launcher entry of a
     * visible app can close it on some devices.
     */
    override fun onTrimMemory(level: Int) {
        super.onTrimMemory(level)
        CrashLog.add(this, "Android asks to free memory, level $level")
    }

    override fun onStop() {
        super.onStop()
        // The microphone never stays open behind another app.
        speech.cancel()
        applyIcon()
        // Their tap targets point at the launcher entry, which may just have changed.
        TutorWidget.updateAll(this)
    }

    /** Android 13+ remembers the splash theme for the next starts. */
    private fun applySplash(theme: String?) {
        if (Build.VERSION.SDK_INT < 33) return
        splashScreen.setSplashScreenTheme(
            when (theme) {
                "olive" -> R.style.LaunchTheme_Olive
                "sea" -> R.style.LaunchTheme_Sea
                "rose" -> R.style.LaunchTheme_Rose
                "sunset" -> R.style.LaunchTheme_Sunset
                "mocha" -> R.style.LaunchTheme_Mocha
                "oled" -> R.style.LaunchTheme_Oled
                else -> R.style.LaunchTheme
            }
        )
    }

    private fun applyIcon() {
        val theme = getSharedPreferences("icon", MODE_PRIVATE).getString("theme", null) ?: return
        val aliases = mapOf("sakura" to "IconSakura", "olive" to "IconOlive", "sea" to "IconSea",
            "rose" to "IconRose", "sunset" to "IconSunset", "mocha" to "IconMocha", "oled" to "IconOled")
        val wanted = aliases[theme] ?: return
        // The new entry is enabled first, so there is never none.
        for (alias in aliases.values.sortedBy { it != wanted }) {
            val component = ComponentName(this, "$packageName.$alias")
            val enabled = if (alias == wanted) {
                PackageManager.COMPONENT_ENABLED_STATE_ENABLED
            } else {
                PackageManager.COMPONENT_ENABLED_STATE_DISABLED
            }
            val current = packageManager.getComponentEnabledSetting(component)
            val isDefault = current == PackageManager.COMPONENT_ENABLED_STATE_DEFAULT
            // Untouched entries already match the manifest: only Sakura is on.
            if (current == enabled || isDefault && (alias == "IconSakura") == (alias == wanted)) continue
            packageManager.setComponentEnabledSetting(component, enabled, PackageManager.DONT_KILL_APP)
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
    }

    override fun onResume() {
        super.onResume()
        requestHighestRefreshRate()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        CrashLog.install(this)

        val tts = JapaneseTtsService(this)
        ttsService = tts
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.tutor/tts")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isAvailable" -> result.success(tts.isAvailable())
                    "speak" -> {
                        val text = call.argument<String>("text")?.trim().orEmpty()
                        if (text.isEmpty()) {
                            result.error("invalid_argument", "Text to speak cannot be empty.", null)
                        } else {
                            tts.speak(
                                text = text,
                                slow = call.argument<Boolean>("slow") == true,
                                languageTag = call.argument<String>("language") ?: "ja-JP",
                                onError = { err -> mainHandler.post { android.util.Log.w("Tutor", "TTS error: $err") } },
                            )
                            result.success(true)
                        }
                    }
                    "stop" -> {
                        tts.stop()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, methodName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getRuntimeInfo" -> result.success(
                        mapOf(
                            "platform" to "android",
                            "runtimeName" to "LiteRT-LM",
                            "ready" to true,
                        ),
                    )
                    "runMiniBenchmark" -> runMiniBenchmark(result)
                    "getInstalledModels" -> result.success(installedModels())
                    "downloadModel" -> startDownload(
                        call.argument<String>("modelId"),
                        call.argument<String>("modelName"),
                        call.argument<String>("modelUri"),
                        call.argument<String>("authorizationToken"),
                        result,
                    )
                    "cancelDownload" -> {
                        ModelDownloadService.cancel(this)
                        result.success(null)
                    }
                    "loadModel" -> loadModel(call.argument<String>("modelId"), result)
                    "unloadModel" -> unloadModel(result)
                    "deleteModel" -> deleteModel(call.argument<String>("modelId"), result)
                    "setSystemPrompt" -> setSystemPrompt(
                        call.argument<String>("prompt"),
                        call.argument<Boolean>("tools") ?: true,
                        result,
                    )
                    "resetConversation" -> resetConversation(result)
                    "generateTitle" -> generateTitle(
                        call.argument<String>("prompt"),
                        call.argument<String>("response"),
                        result,
                    )
                    else -> result.notImplemented()
                }
            }

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, downloadEventName)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    downloadSink = events
                    DownloadProgressBus.listener = { event -> mainHandler.post { downloadSink?.success(event) } }
                    val prefs = getSharedPreferences(ModelDownloadService.PREFS, MODE_PRIVATE)
                    val storedKeys = prefs.all.keys.filter { it.startsWith("download_event_") }
                    if (ModelDownloadService.isRunning) {
                        // Replay only the state of a download that is still running.
                        storedKeys.mapNotNull { prefs.getString(it, null) }.forEach { raw ->
                            runCatching {
                                val json = org.json.JSONObject(raw)
                                val event = json.keys().asSequence().associateWith { key -> json.opt(key).takeUnless { it == org.json.JSONObject.NULL } }
                                events?.success(event)
                            }
                        }
                    } else if (storedKeys.isNotEmpty()) {
                        // Nothing is downloading, so old events are stale. Replaying them made
                        // Dart load the model a second time and show a "ready" toast on every launch.
                        prefs.edit().apply { storedKeys.forEach { remove(it) } }.apply()
                    }
                }
                override fun onCancel(arguments: Any?) {
                    downloadSink = null
                    DownloadProgressBus.listener = null
                }
            })

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, generationEventName)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    generationSink = events
                    val args = arguments as? Map<*, *>
                    val prompt = args?.get("prompt") as? String
                    val imagePaths = (args?.get("imagePaths") as? List<*>)
                        ?.filterIsInstance<String>()
                        ?: emptyList()
                    if (prompt.isNullOrBlank()) {
                        events?.error("invalid_argument", "A non-empty prompt is required.", null)
                    } else {
                        generate(prompt, imagePaths)
                    }
                }

                override fun onCancel(arguments: Any?) {
                    generationSink = null
                    cancelGeneration()
                }
            })

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, attachmentChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "pickImage" -> pickImage(result)
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.tutor/network")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isWifiConnected" -> result.success(isWifiConnected())
                    else -> result.notImplemented()
                }
            }

        // Loaded up front, so the first answer is already audible. Follows the
        // system sounds: silent when the phone is.
        val sounds = SoundPool.Builder()
            .setMaxStreams(2)
            .setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build(),
            )
            .build()
        val right = sounds.load(this, R.raw.answer_right, 1)
        val wrong = sounds.load(this, R.raw.answer_wrong, 1)
        val finale = sounds.load(this, R.raw.finale, 1)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.tutor/app")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "setIcon" -> {
                        getSharedPreferences("icon", MODE_PRIVATE).edit()
                            .putString("theme", call.arguments as? String).apply()
                        applySplash(call.arguments as? String)
                        result.success(null)
                    }
                    "widgets" -> {
                        TutorWidget.preferences(this).edit()
                            .putString("data", JSONObject(call.arguments as Map<*, *>).toString()).apply()
                        TutorWidget.updateAll(this)
                        result.success(null)
                    }
                    // Android needs this switch once; without it the install dialog gets lost.
                    "allowInstalls" -> {
                        val allowed = packageManager.canRequestPackageInstalls()
                        if (!allowed) {
                            startActivity(
                                Intent(
                                    Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                    Uri.parse("package:$packageName"),
                                ),
                            )
                        }
                        result.success(allowed)
                    }
                    "log" -> {
                        CrashLog.add(this, call.arguments as? String ?: "")
                        result.success(null)
                    }
                    "pathLog" -> {
                        CrashLog.add(this, call.arguments as? String ?: "", CrashLog.PATH)
                        result.success(null)
                    }
                    "exportLog" -> exportLog(result)
                    "memoryKill" -> result.success(MemoryGuard.killedModel(this))
                    "answerSound" -> {
                        val sound = if (call.arguments == true) right else wrong
                        sounds.play(sound, 1f, 1f, 1, 0, 1f)
                        result.success(null)
                    }
                    "finaleSound" -> {
                        sounds.play(finale, 1f, 1f, 1, 0, 1f)
                        result.success(null)
                    }
                    "installUpdate" -> thread {
                        try {
                            installApk(this, File(call.arguments as String))
                            runOnUiThread { result.success(null) }
                        } catch (error: Throwable) {
                            runOnUiThread { result.error("update", error.message, null) }
                        }
                    }
                    "saveFile" -> saveFile(
                        call.argument<String>("name").orEmpty(),
                        call.argument<String>("path").orEmpty(),
                        result,
                    )
                    "openFile" -> openFile(result)
                    "listen" -> speech.listen(call.argument<String>("language").orEmpty(), result)
                    "finishListening" -> {
                        speech.finish()
                        result.success(null)
                    }
                    "cancelListening" -> {
                        speech.cancel()
                        result.success(null)
                    }
                    "speechStatus" -> speech.status(call.argument<String>("language").orEmpty(), result)
                    "downloadSpeech" -> result.success(speech.download(call.argument<String>("language").orEmpty()))
                    "restart" -> restartApp()
                    "reset" -> resetApp(keepModels = call.argument<Boolean>("keepModels") ?: true)
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.tutor/reminder")
            .setMethodCallHandler { call, result ->
                val prefs = ReminderReceiver.preferences(this)
                val kind = ReminderReceiver.Kind.of(call.argument<String>("kind"))
                when (call.method) {
                    // What a tapped notification asked to see, once.
                    "takeOpened" -> {
                        val fromRecents = intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
                        result.success(intent.getStringExtra(ReminderReceiver.EXTRA_OPEN).takeUnless { fromRecents })
                        intent.removeExtra(ReminderReceiver.EXTRA_OPEN)
                    }
                    "get" -> result.success(
                        mapOf(
                            "enabled" to (prefs.getBoolean("${kind.prefix}enabled", false) && mayNotify()),
                            "hour" to prefs.getInt("${kind.prefix}hour", kind.hour),
                            "minute" to prefs.getInt("${kind.prefix}minute", 0),
                        )
                    )
                    "set" -> {
                        prefs.edit()
                            .putBoolean("${kind.prefix}enabled", call.argument<Boolean>("enabled") == true)
                            .putInt("${kind.prefix}hour", call.argument<Int>("hour") ?: kind.hour)
                            .putInt("${kind.prefix}minute", call.argument<Int>("minute") ?: 0)
                            .putString("${kind.prefix}title", call.argument<String>("title"))
                            .putString("${kind.prefix}body", call.argument<String>("body"))
                            .apply {
                                if (kind == ReminderReceiver.Kind.DUE) {
                                    putString("idle", call.argument<String>("idle"))
                                    putString("lines", JSONArray(call.argument<List<String>>("lines").orEmpty()).toString())
                                }
                            }
                            .apply()
                        ReminderReceiver.schedule(this, kind)
                        if (kind == ReminderReceiver.Kind.DUE) {
                            ReminderReceiver.schedule(this, ReminderReceiver.Kind.NIGHT)
                        }
                        if (mayNotify() || call.argument<Boolean>("enabled") != true) {
                            result.success(true)
                        } else {
                            pendingReminder = result
                            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), REMINDER_PERMISSION)
                        }
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.tutor/power")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getPowerState" -> result.success(powerState())
                    else -> result.notImplemented()
                }
            }

        val secrets = SecretStore(applicationContext)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.tutor/secrets")
            .setMethodCallHandler { call, result ->
                val name = call.argument<String>("name").orEmpty()
                try {
                    when (call.method) {
                        "read" -> result.success(secrets.read(name))
                        "write" -> {
                            secrets.write(name, call.argument<String>("value").orEmpty())
                            result.success(null)
                        }
                        "delete" -> {
                            secrets.delete(name)
                            result.success(null)
                        }
                        else -> result.notImplemented()
                    }
                } catch (error: Exception) {
                    // Without details: they could end up in a log or on screen.
                    result.error("secret_failed", "The secure storage is not available.", null)
                }
            }

        val testChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.tutor/model_test")
        testChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "run" -> runModelTest(call.arguments as? String, testChannel, result)
                "cancel" -> {
                    testJob?.cancel()
                    try { modelTest?.running?.cancelProcess() } catch (_: Throwable) {}
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.tutor/share")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "shareText" -> shareText(
                        call.argument<String>("title").orEmpty(),
                        call.argument<String>("text").orEmpty(),
                        result,
                    )
                    else -> result.notImplemented()
                }
            }
    }

    private var testJob: Job? = null
    private var modelTest: ModelTest? = null

    /** Takes the engine for the whole test. The app loads its model again afterwards. */
    private fun runModelTest(modelId: String?, channel: MethodChannel, result: MethodChannel.Result) {
        val file = modelDirectory.listFiles()?.firstOrNull { it.nameWithoutExtension == modelId && it.extension == "litertlm" }
        if (file == null || testJob?.isActive == true) {
            result.error("test_unavailable", "The model is not installed or a test is already running.", null)
            return
        }
        // A half-downloaded file crashes the native engine instead of reporting an error.
        if (ModelDownloadService.isRunning || file.length() < 20L * 1024L * 1024L) {
            result.error("model_corrupt", "The downloaded model file is incomplete or corrupted. Please re-download it.", null)
            return
        }
        val tools = listOf(tool(JapaneseDictionaryTool(getDatabasePath("tutor_learning.db").absolutePath)))
        val test = ModelTest(this, file, customSystemPrompt ?: DEFAULT_SYSTEM_PROMPT, tools, engineSetting) { done, total, label ->
            runOnUiThread { channel.invokeMethod("progress", mapOf("done" to done, "total" to total, "label" to label)) }
        }
        modelTest = test
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        testJob = scope.launch {
            try {
                engineMutex.withLock {
                    stopGeneration()
                    withContext(Dispatchers.IO) {
                        conversation?.close()
                        conversation = null
                        engine?.close()
                        engine = null
                        loadedModelId = null
                        test.run()
                    }
                }
                result.success(mapOf("path" to test.location, "json" to test.json))
            } catch (cancelled: CancellationException) {
                result.success(null)
                throw cancelled
            } catch (error: Throwable) {
                result.error("test_failed", error.message ?: "The test could not be run.", null)
            } finally {
                window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                modelTest = null
            }
        }
    }

    /** Wi-Fi and Ethernet both count as unmetered connections for downloads. */
    private fun isWifiConnected(): Boolean {
        return try {
            val manager = getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
            val network = manager.activeNetwork ?: return false
            val capabilities = manager.getNetworkCapabilities(network) ?: return false
            capabilities.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) ||
                capabilities.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET)
        } catch (_: Throwable) {
            false
        }
    }

    private var pendingReminder: MethodChannel.Result? = null

    private fun mayNotify(): Boolean = Build.VERSION.SDK_INT < 33 ||
        checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == SpeechInput.PERMISSION) {
            speech.onPermissionResult(grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED)
        }
        if (requestCode == REMINDER_PERMISSION) {
            pendingReminder?.success(grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED)
            pendingReminder = null
        }
    }

    /**
     * Deletes all app data and starts the app again, as if it were newly installed. The process ends
     * right after deleting, so nothing in memory can write old data back.
     */
    private fun resetApp(keepModels: Boolean) {
        stopService(Intent(this, ModelDownloadService::class.java))
        (getSystemService(NOTIFICATION_SERVICE) as android.app.NotificationManager).cancelAll()
        SecretStore.deleteKey()
        // Unfinished downloads (.part) are not worth keeping.
        val models = if (keepModels) modelDirectory.listFiles { file -> file.extension == "litertlm" }.orEmpty().toSet() else emptySet()
        // "lib" and the code cache belong to the installation, not to the learner.
        dataDir.listFiles()?.filter { it.name != "lib" && it.name != "code_cache" }?.forEach { root ->
            root.walkBottomUp().filter { it !in models }.forEach { it.delete() }
        }
        restartApp()
    }

    private fun restartApp() {
        startActivity(Intent.makeRestartActivityTask(componentName))
        Runtime.getRuntime().exit(0)
    }

    /** Writes [text] to a file the learner places with the system dialog. */
    private fun saveFile(name: String, path: String, result: MethodChannel.Result) {
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "application/json"
            putExtra(Intent.EXTRA_TITLE, name)
        }
        startFileDialog(intent, SAVE_FILE_REQUEST, path, result)
    }

    private fun openFile(result: MethodChannel.Result) {
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            // Cloud drives do not agree on the type of a .json file.
            type = "*/*"
        }
        startFileDialog(intent, OPEN_FILE_REQUEST, null, result)
    }

    private fun startFileDialog(intent: Intent, request: Int, path: String?, result: MethodChannel.Result) {
        if (pendingFileResult != null) {
            result.error("picker_busy", "A file dialog is already open.", null)
            return
        }
        pendingFileResult = result
        pendingFilePath = path
        try {
            startActivityForResult(intent, request)
        } catch (error: Throwable) {
            pendingFileResult = null
            result.error("picker_unavailable", error.message ?: "No file picker is available.", null)
        }
    }

    private fun finishFileDialog(request: Int, uri: Uri?) {
        val pending = pendingFileResult ?: return
        val path = pendingFilePath
        pendingFileResult = null
        pendingFilePath = null
        val saving = request == SAVE_FILE_REQUEST
        if (uri == null) {
            pending.success(if (saving) false else null)
            return
        }
        thread {
            val done = runCatching<Any> {
                if (saving) {
                    // "wt" truncates a file that is being overwritten.
                    contentResolver.openOutputStream(uri, "wt")!!.use { out -> File(path.orEmpty()).inputStream().use { it.copyTo(out) } }
                    true
                } else {
                    // A copy, because a backup with many pictures is too large to pass on.
                    val copy = File(cacheDir, "restore.json")
                    contentResolver.openInputStream(uri)!!.use { input -> copy.outputStream().use { input.copyTo(it) } }
                    copy.absolutePath
                }
            }
            runOnUiThread {
                done.fold(
                    { pending.success(it) },
                    { pending.error("file_failed", it.message, null) },
                )
            }
        }
    }

    /** Battery level in percent (-1 when unknown) and whether the phone is plugged in. */
    private fun powerState(): Map<String, Any> {
        val battery = registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
        val level = battery?.getIntExtra(BatteryManager.EXTRA_LEVEL, -1) ?: -1
        val scale = battery?.getIntExtra(BatteryManager.EXTRA_SCALE, -1) ?: -1
        val plugged = battery?.getIntExtra(BatteryManager.EXTRA_PLUGGED, 0) ?: 0
        return mapOf(
            "level" to if (level >= 0 && scale > 0) level * 100 / scale else -1,
            "charging" to (plugged != 0),
        )
    }

    private fun shareText(title: String, text: String, result: MethodChannel.Result) {
        try {
            val send = Intent(Intent.ACTION_SEND).apply {
                type = "text/plain"
                putExtra(Intent.EXTRA_SUBJECT, title.ifBlank { "Tutor chat" })
                putExtra(Intent.EXTRA_TEXT, text)
            }
            startActivity(Intent.createChooser(send, title.ifBlank { "Tutor chat" }))
            result.success(true)
        } catch (error: Throwable) {
            result.error("share_failed", error.message ?: "Could not open the share sheet.", null)
        }
    }

    private fun exportLog(result: MethodChannel.Result) {
        if (pendingLogResult != null) {
            result.success(false)
            return
        }
        pendingLogResult = result
        val name = "tutor-log-" + java.text.SimpleDateFormat("yyyyMMdd-HHmm", java.util.Locale.US).format(java.util.Date()) + ".txt"
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "text/plain"
            putExtra(Intent.EXTRA_TITLE, name)
        }
        try {
            startActivityForResult(intent, SAVE_LOG_REQUEST)
        } catch (error: Throwable) {
            pendingLogResult = null
            result.error("export_failed", error.message ?: "No file picker is available.", null)
        }
    }

    private fun writeLog(uri: Uri?) {
        val pending = pendingLogResult ?: return
        pendingLogResult = null
        if (uri == null) {
            pending.success(false)
            return
        }
        thread {
            val saved = runCatching {
                contentResolver.openOutputStream(uri)!!.use { it.write(CrashLog.report(this).toByteArray()) }
            }
            runOnUiThread {
                saved.fold(
                    { pending.success(true) },
                    { pending.error("export_failed", it.message, null) },
                )
            }
        }
    }

    private fun pickImage(result: MethodChannel.Result) {
        if (pendingPickResult != null) {
            result.error("picker_busy", "An image picker is already open.", null)
            return
        }
        pendingPickResult = result
        val intent = Intent(Intent.ACTION_GET_CONTENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "image/*"
        }
        try {
            startActivityForResult(intent, pickImageRequest)
        } catch (error: Throwable) {
            pendingPickResult = null
            result.error("picker_unavailable", error.message ?: "No image picker is available.", null)
        }
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == SAVE_LOG_REQUEST) {
            writeLog(data?.data.takeIf { resultCode == RESULT_OK })
            return
        }
        if (requestCode == SAVE_FILE_REQUEST || requestCode == OPEN_FILE_REQUEST) {
            finishFileDialog(requestCode, data?.data.takeIf { resultCode == RESULT_OK })
            return
        }
        if (requestCode != pickImageRequest) return
        val pending = pendingPickResult ?: return
        pendingPickResult = null
        val uri = data?.data
        if (resultCode != RESULT_OK || uri == null) {
            pending.success(null)
            return
        }
        scope.launch {
            try {
                val stored = withContext(Dispatchers.IO) { storeAttachment(uri) }
                pending.success(stored)
            } catch (error: Throwable) {
                pending.error("attachment_failed", error.message ?: "Could not read that image.", null)
            }
        }
    }

    /** Copies the picked picture into app storage, scaled down for the model. */
    private fun storeAttachment(uri: Uri): Map<String, Any> {
        val directory = File(filesDir, "attachments").apply { mkdirs() }
        val target = File(directory, "image_${System.currentTimeMillis()}.jpg")

        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        contentResolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, bounds) }
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) {
            error("That file is not a readable image.")
        }

        // Camera pictures are often stored sideways and rely on EXIF. Re-encode
        // the pixels upright so the chat and the model both see them correctly.
        val orientation = runCatching {
            contentResolver.openInputStream(uri)?.use { input ->
                ExifInterface(input).getAttributeInt(
                    ExifInterface.TAG_ORIENTATION,
                    ExifInterface.ORIENTATION_NORMAL,
                )
            }
        }.getOrNull() ?: ExifInterface.ORIENTATION_NORMAL

        val maxSide = 1280
        var sampleSize = 1
        while (bounds.outWidth / (sampleSize * 2) >= maxSide &&
            bounds.outHeight / (sampleSize * 2) >= maxSide
        ) {
            sampleSize *= 2
        }
        val options = BitmapFactory.Options().apply { inSampleSize = sampleSize }
        val bitmap = contentResolver.openInputStream(uri)?.use {
            BitmapFactory.decodeStream(it, null, options)
        } ?: error("The selected image could not be opened.")

        val scale = minOf(1f, maxSide.toFloat() / maxOf(bitmap.width, bitmap.height))
        val matrix = Matrix()
        if (scale < 1f) matrix.postScale(scale, scale)
        when (orientation) {
            ExifInterface.ORIENTATION_ROTATE_90 -> matrix.postRotate(90f)
            ExifInterface.ORIENTATION_ROTATE_180 -> matrix.postRotate(180f)
            ExifInterface.ORIENTATION_ROTATE_270 -> matrix.postRotate(270f)
            ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> matrix.postScale(-1f, 1f)
            ExifInterface.ORIENTATION_FLIP_VERTICAL -> matrix.postScale(1f, -1f)
            ExifInterface.ORIENTATION_TRANSPOSE -> {
                matrix.postRotate(90f)
                matrix.postScale(-1f, 1f)
            }
            ExifInterface.ORIENTATION_TRANSVERSE -> {
                matrix.postRotate(270f)
                matrix.postScale(-1f, 1f)
            }
        }
        val transformed = if (matrix.isIdentity) {
            bitmap
        } else {
            Bitmap.createBitmap(bitmap, 0, 0, bitmap.width, bitmap.height, matrix, true)
        }
        try {
            FileOutputStream(target).use { out ->
                transformed.compress(Bitmap.CompressFormat.JPEG, 88, out)
            }
        } finally {
            if (transformed !== bitmap) transformed.recycle()
            bitmap.recycle()
        }

        val displayName = runCatching {
            contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
                ?.use { cursor -> if (cursor.moveToFirst()) cursor.getString(0) else null }
        }.getOrNull()
        return mapOf(
            "path" to target.absolutePath,
            "name" to (displayName ?: target.name),
            "sizeBytes" to target.length(),
        )
    }

    private fun installedModels(): List<Map<String, Any>> = modelDirectory.listFiles()
        ?.filter { it.isFile && it.extension == "litertlm" }
        ?.map { file -> mapOf("id" to file.nameWithoutExtension, "path" to file.absolutePath, "sizeBytes" to file.length()) }
        ?: emptyList()

    private fun runMiniBenchmark(result: MethodChannel.Result) {
        scope.launch {
            try {
                val profile = withContext(Dispatchers.Default) {
                    val manager = getSystemService(ACTIVITY_SERVICE) as ActivityManager
                    val memory = ActivityManager.MemoryInfo()
                    manager.getMemoryInfo(memory)
                    val samples = mutableListOf<Long>()
                    var checksum = 1L
                    repeat(3) {
                        val start = System.nanoTime()
                        for (i in 0 until 350_000) {
                            checksum = (checksum xor i.toLong()) * 0x45d9f3bL
                        }
                        samples += (System.nanoTime() - start) / 1_000_000L
                    }
                    if (checksum == Long.MIN_VALUE) android.util.Log.d("Tutor", "benchmark checksum")
                    val benchmarkMillis = samples.sorted()[samples.size / 2].toInt().coerceAtLeast(1)
                    val totalMb = (memory.totalMem / (1024 * 1024)).toInt()
                    val availableMb = (memory.availMem / (1024 * 1024)).toInt()
                    val cores = Runtime.getRuntime().availableProcessors()
                    val recommended = if (totalMb >= 10_240 && availableMb >= 4_096 && cores >= 6 && benchmarkMillis <= 60) "gemma-4-E4B-it" else "gemma-4-E2B-it"
                    mapOf(
                        "totalMemoryMb" to totalMb,
                        "availableMemoryMb" to availableMb,
                        "processorCount" to cores,
                        "benchmarkMillis" to benchmarkMillis,
                        "recommendedModelId" to recommended,
                    )
                }
                result.success(profile)
            } catch (error: Throwable) {
                result.error("benchmark_failed", error.message ?: "Could not check this device.", null)
            }
        }
    }

    private fun startDownload(modelId: String?, modelName: String?, modelUri: String?, token: String?, result: MethodChannel.Result) {
        if (modelId.isNullOrBlank() || modelUri.isNullOrBlank()) {
            result.error("invalid_argument", "modelId and modelUri are required.", null)
            return
        }
        val uri = runCatching { java.net.URL(modelUri) }.getOrElse {
            result.error("invalid_url", "The model download URL is invalid.", null)
            return
        }
        if (uri.protocol != "https" || uri.host != "huggingface.co") {
            result.error("invalid_url", "Only HTTPS downloads from huggingface.co are allowed.", null)
            return
        }
        if (!uri.path.endsWith(".litertlm")) {
            result.error("invalid_model_file", "Only .litertlm model files can be downloaded.", null)
            return
        }
        if (Build.VERSION.SDK_INT >= 33 && checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 841)
        }
        ModelDownloadService.start(this, modelId, modelName ?: modelId, modelUri, token)
        result.success(null)
    }

    private fun loadModel(modelId: String?, result: MethodChannel.Result) {
        if (modelId.isNullOrBlank()) {
            result.error("invalid_argument", "modelId is required.", null)
            return
        }
        val modelFile = modelDirectory.listFiles()?.filterIsInstance<File>()?.firstOrNull {
            it.nameWithoutExtension == modelId && it.extension == "litertlm"
        }
        if (modelFile == null) {
            result.error("model_missing", "Download this model before loading it.", null)
            return
        }
        if (ModelDownloadService.isRunning) {
            result.error("model_downloading", "The model is still downloading in the background. Please wait for the download to complete.", null)
            return
        }
        if (modelFile.length() < 20L * 1024L * 1024L) {
            modelFile.delete()
            result.error("model_corrupt", "The downloaded model file is incomplete or corrupted. Please re-download it.", null)
            return
        }
        scope.launch {
            try {
                engineMutex.withLock {
                    // A running generation still uses the engine that is about to be replaced.
                    stopGeneration()
                    withContext(Dispatchers.IO) {
                        if (loadedModelId == modelId && engine != null && conversation != null) {
                            return@withContext
                        }
                        val started = SystemClock.elapsedRealtime()
                        // Drop the old state first so a failed load never leaves a closed engine behind.
                        conversation?.close()
                        conversation = null
                        engine?.close()
                        engine = null
                        loadedModelId = null
                        // Left behind when a test crashed the app.
                        ModelTest.clearCache(this@MainActivity)
                        CrashLog.add(this@MainActivity, "Loading $modelId")
                        MemoryGuard.loading(this@MainActivity, modelId)
                        val loaded = EngineLoader.load(this@MainActivity, modelFile)
                        val ready = loaded.engine
                        engineSetting = loaded.backend + if (loaded.speculative) " + MTP" else ""
                        engine = ready
                        conversation = createTutorConversation(ready)
                        loadedModelId = modelId
                        MemoryGuard.loaded(this@MainActivity)
                        android.util.Log.i("Tutor", "Loaded $modelId in ${SystemClock.elapsedRealtime() - started} ms")
                        Unit
                    }
                }
                result.success(null)
            } catch (error: Throwable) {
                MemoryGuard.clear(this@MainActivity)
                CrashLog.add(this@MainActivity, "Loading $modelId failed: ${android.util.Log.getStackTraceString(error)}")
                result.error("model_load_failed", error.message ?: "The model could not be loaded.", null)
            }
        }
    }

    private fun unloadModel(result: MethodChannel.Result) {
        scope.launch {
            try {
                replacingEngine { conversation?.close(); conversation = null; engine?.close(); engine = null; loadedModelId = null }
                MemoryGuard.clear(this@MainActivity)
                result.success(null)
            } catch (error: Throwable) {
                result.error("model_unload_failed", error.message, null)
            }
        }
    }

    private fun deleteModel(modelId: String?, result: MethodChannel.Result) {
        if (modelId.isNullOrBlank() || modelId.contains('/') || modelId.contains('\\')) {
            result.error("invalid_argument", "A valid model id is required.", null)
            return
        }
        scope.launch {
            try {
                replacingEngine {
                    if (loadedModelId == modelId) {
                        conversation?.close(); conversation = null
                        engine?.close(); engine = null
                        loadedModelId = null
                        MemoryGuard.clear(this@MainActivity)
                    }
                    val file = File(modelDirectory, "$modelId.litertlm")
                    if (file.exists() && !file.delete()) error("Could not remove the model file.")
                }
                result.success(null)
            } catch (error: Throwable) {
                result.error("model_delete_failed", error.message ?: "The model could not be removed.", null)
            }
        }
    }

    private fun setSystemPrompt(prompt: String?, tools: Boolean, result: MethodChannel.Result) {
        val cleaned = prompt?.trim().orEmpty()
        // The learner may write 8000. The app adds its rules and the learner's progress to that.
        if (cleaned.length < 20 || cleaned.length > 12_000) {
            result.error("invalid_argument", "The system prompt must contain 20 to 12000 characters.", null)
            return
        }
        scope.launch {
            try {
                replacingEngine {
                    customSystemPrompt = cleaned
                    toolsEnabled = tools
                    conversation?.close()
                    conversation = engine?.let(::createTutorConversation)
                }
                result.success(null)
            } catch (error: Throwable) {
                result.error("system_prompt_update_failed", error.message ?: "Could not update the system prompt.", null)
            }
        }
    }

    private fun resetConversation(result: MethodChannel.Result) {
        scope.launch {
            try {
                replacingEngine {
                    conversation?.close()
                    conversation = engine?.let(::createTutorConversation)
                }
                result.success(null)
            } catch (error: Throwable) {
                result.error("conversation_reset_failed", error.message, null)
            }
        }
    }

    private fun generate(prompt: String, imagePaths: List<String> = emptyList()) {
        cancelGeneration()
        cancelTitle()
        // Bound to this request, so a cancelled run can never end the stream of the next one.
        val sink = generationSink
        generationJob = scope.launch {
            if (engineMutex.isLocked) {
                sink?.error("model_loading", "The model is still loading. Please try again in a moment.", null)
                return@launch
            }
            val activeEngine = engine
            val activeConversation = conversation
            if (activeEngine == null || activeConversation == null || loadedModelId == null) {
                sink?.error("model_not_loaded", "Load a downloaded model before sending a prompt.", null)
                return@launch
            }
            val log = this@MainActivity
            try {
                titleJob?.join()
                CrashLog.add(log, "Answer started on $engineSetting, ${imagePaths.size} images")
                activeConversation.sendMessageAsync(buildContents(prompt, imagePaths))
                    .catch { error ->
                        CrashLog.add(log, "Answer failed: ${error.message}")
                        sink?.error("generation_failed", error.message, null)
                    }
                    .collect { message ->
                        val text = message.contents.contents
                            .filterIsInstance<Content.Text>()
                            .joinToString(separator = "") { it.text }
                        if (text.isNotEmpty()) sink?.success(text)
                    }
            } catch (error: Throwable) {
                sink?.error("generation_failed", error.message, null)
            } finally {
                CrashLog.add(log, "Answer ended")
                sink?.endOfStream()
            }
        }
    }

    /** Text plus any readable image files, so vision-capable models can see them. */
    private fun buildContents(prompt: String, imagePaths: List<String>): Contents {
        val contents = mutableListOf<Content>()
        for (path in imagePaths) {
            val file = File(path)
            if (file.isFile && file.length() > 0) {
                contents += Content.ImageFile(file.absolutePath)
            }
        }
        if (contents.isEmpty()) return Contents.of(prompt)
        contents += Content.Text(prompt)
        return Contents.of(*contents.toTypedArray())
    }

    private fun generateTitle(prompt: String?, response: String?, result: MethodChannel.Result) {
        val activeEngine = engine
        // On the CPU a model-written title costs seconds; the app keeps its quick title.
        if (engineSetting.startsWith("CPU")) {
            result.success("")
            return
        }
        if (activeEngine == null || prompt.isNullOrBlank() || engineMutex.isLocked || generationJob?.isActive == true) {
            result.success("")
            return
        }
        cancelTitle()
        titleJob = scope.launch {
            try {
                val title = withContext(Dispatchers.IO) {
                    val own = activeEngine.createConversation(
                        ConversationConfig(
                            systemInstruction = Contents.of(
                                "Create a clear, concise title for a language learning chat. Write it in the language of the learner's question. Return only 3 to 6 words, with no quotation marks or punctuation.",
                            ),
                        ),
                    )
                    titleConversation = own
                    var finished = false
                    try {
                        val titlePrompt = "Give this chat a short title. Learner's first question: ${prompt.take(800)}. Tutor's answer: ${(response ?: "").take(800)}"
                        val output = StringBuilder()
                        own.sendMessageAsync(titlePrompt).collect { message ->
                            output.append(
                                message.contents.contents
                                    .filterIsInstance<Content.Text>()
                                    .joinToString(separator = "") { it.text },
                            )
                        }
                        finished = true
                        output.toString().trim().trim('"', '\'', '.', ':', ' ')
                            .replace(Regex("\\s+"), " ")
                            .take(48)
                    } finally {
                        titleConversation = null
                        if (!finished) runCatching { own.cancelProcess() }
                        own.close()
                    }
                }
                result.success(title)
            } catch (_: CancellationException) {
                // The chat needs the model; the quick title stays.
                result.success("")
            } catch (error: Throwable) {
                result.error("title_generation_failed", error.message ?: "Could not create a chat title.", null)
            }
        }
    }

    /** The learned language from the settings; see `LearningLanguage` in Dart. */
    private fun learningCode(): String = runCatching {
        SQLiteDatabase.openDatabase(getDatabasePath("tutor_learning.db").absolutePath, null, SQLiteDatabase.OPEN_READONLY).use { db ->
            db.rawQuery("SELECT value FROM app_settings WHERE key = 'learning_language'", null).use {
                if (it.moveToFirst()) it.getString(0) else "ja"
            }
        }
    }.getOrDefault("ja")

    /** The dictionary is Japanese; the profile lives in the learned language's database. */
    private fun learningTools() = learningCode().let { code ->
        val japanese = code == "ja"
        val profile = if (japanese) "tutor_learning.db" else "tutor_learning_$code.db"
        listOfNotNull(
            if (japanese) tool(JapaneseDictionaryTool(getDatabasePath("tutor_learning.db").absolutePath)) else null,
            tool(LearnerProfileTool(getDatabasePath(profile).absolutePath)),
        )
    }

    private fun createTutorConversation(activeEngine: Engine): Conversation = activeEngine.createConversation(
        ConversationConfig(
            systemInstruction = Contents.of(customSystemPrompt ?: DEFAULT_SYSTEM_PROMPT),
            tools = if (toolsEnabled) learningTools() else emptyList(),
            // Calmer than the model's own default: a small model otherwise drifts into the
            // language it teaches and makes up words.
            samplerConfig = SamplerConfig(topK = 40, topP = 0.95, temperature = 0.6),
        ),
    )

    companion object {
        /**
         * Serializes everything that replaces or closes an engine. One for the whole process: when
         * Android recreates the activity, the old one may still be closing its engine.
         */
        private val engineMutex = Mutex()

        private const val REMINDER_PERMISSION = 842
        const val DEFAULT_SYSTEM_PROMPT = """You are Tutor, a patient and practical Japanese language tutor. Adapt explanations to the learner's apparent level and keep the conversation encouraging, clear, and useful.

Teach Japanese accurately. When relevant, include kanji, kana reading, romaji only when it helps, and a natural English meaning. Explain nuance, politeness, and grammar briefly. Do not present uncertain claims as facts; say when context is needed.

For Japanese vocabulary lookup requests, use the searchJapaneseDictionary tool before answering. Distinguish dictionary results from your own explanation, and do not invent dictionary entries. For requests to create quizzes or flashcards, follow the requested format exactly and make the material level-appropriate. You also have access to the updateLearnerProfile tool to update the learner's profile (targetGoal, currentLevel, grammarFocus, recurringMistakes) when you observe new information about what the learner knows, their goals, focus areas, or recurring mistakes.

Prefer concise answers with examples. Correct learner errors kindly and explain the correction. Ask one focused follow-up question only when it would help the learner continue.

Talk like a good friend, not like a formal teacher: warm, relaxed and encouraging. In every language that has a formal and an informal "you", always use the informal one."""
    }

    override fun onDestroy() {
        MemoryGuard.clear(this)
        speech.cancel()
        ttsService?.shutdown()
        ttsService = null
        cancelGeneration()
        cancelTitle()
        try { modelTest?.running?.cancelProcess() } catch (_: Throwable) {}
        val writing = listOfNotNull(generationJob, titleJob)
        scope.cancel()
        // Not on the main thread: a running answer ends there, and a load may still hold the lock.
        CoroutineScope(Dispatchers.IO).launch {
            engineMutex.withLock {
                withTimeoutOrNull(5_000) { writing.forEach { it.join() } }
                conversation?.close()
                conversation = null
                engine?.close()
                engine = null
            }
        }
        super.onDestroy()
    }
}
