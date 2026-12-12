package com.misterb0.tutor

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.os.StatFs
import androidx.core.app.NotificationCompat
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

object DownloadProgressBus {
    var listener: ((Map<String, Any?>) -> Unit)? = null

    fun emit(event: Map<String, Any?>) = listener?.invoke(event)
}

class ModelDownloadService : Service() {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private var downloadJob: Job? = null
    private lateinit var notificationManager: NotificationManager
    private lateinit var modelId: String
    private lateinit var modelName: String
    private lateinit var downloadUrl: String
    private var authToken: String? = null

    override fun onCreate() {
        super.onCreate()
        notificationManager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        createNotificationChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_CANCEL -> {
                val active = downloadJob
                if (active?.isActive == true) active.cancel() else stopSelf(startId)
                return START_NOT_STICKY
            }
            ACTION_START -> {
                if (downloadJob?.isActive == true) {
                    val requestedId = intent.getStringExtra(EXTRA_MODEL_ID)
                    if (requestedId != modelId) {
                        DownloadProgressBus.emit(mapOf("modelId" to requestedId, "status" to "failed", "message" to "Another model is already downloading."))
                        return START_NOT_STICKY
                    }
                    return START_NOT_STICKY
                }
                modelId = intent.getStringExtra(EXTRA_MODEL_ID).orEmpty()
                modelName = intent.getStringExtra(EXTRA_MODEL_NAME).orEmpty().ifBlank { modelId }
                downloadUrl = intent.getStringExtra(EXTRA_URL).orEmpty()
                authToken = intent.getStringExtra(EXTRA_TOKEN)
                if (modelId.isBlank() || downloadUrl.isBlank()) {
                    stopSelf(startId)
                    return START_NOT_STICKY
                }
                startForegroundCompat(buildNotification("Preparing download", 0, false))
                if (downloadJob?.isActive != true) downloadJob = scope.launch { download(startId) }
            }
        }
        return if (intent?.action == ACTION_START) START_REDELIVER_INTENT else START_NOT_STICKY
    }

    private suspend fun download(startId: Int) {
        val fileName = runCatching { URL(downloadUrl).path.substringAfterLast('/') }.getOrDefault("")
        if (!fileName.endsWith(".litertlm") || URL(downloadUrl).host != "huggingface.co") {
            publish("failed", message = "Only LiteRT-LM downloads from Hugging Face are supported.")
            stopSelf(startId)
            return
        }
        val folder = ModelStorage.dir(this)
        val destination = File(folder, fileName)
        val partial = File(folder, "$fileName.part")
        var connection: HttpURLConnection? = null
        isRunning = true
        try {
            publish("started", partial.length(), null, 0)
            withContext(Dispatchers.IO) {
                // Hugging Face announces the SHA-256 of large files; verify it when available.
                val expectedSha = fetchExpectedSha256()
                val digest = expectedSha?.let { MessageDigest.getInstance("SHA-256") }
                if (digest != null && partial.exists() && partial.length() > 0) {
                    // Hash what is already on disk first so a resumed file can still be verified.
                    FileInputStream(partial).use { saved ->
                        val chunk = ByteArray(1024 * 1024)
                        while (true) {
                            currentCoroutineContext().ensureActive()
                            val n = saved.read(chunk)
                            if (n < 0) break
                            digest.update(chunk, 0, n)
                        }
                    }
                }
                connection = (URL(downloadUrl).openConnection() as HttpURLConnection).apply {
                    connectTimeout = 30_000
                    readTimeout = 60_000
                    instanceFollowRedirects = true
                    if (partial.exists() && partial.length() > 0) setRequestProperty("Range", "bytes=${partial.length()}-")
                    if (!authToken.isNullOrBlank()) setRequestProperty("Authorization", "Bearer $authToken")
                    connect()
                }
                val responseCode = connection!!.responseCode
                if (responseCode !in 200..299) throw IllegalStateException("Download failed (HTTP $responseCode).")
                val append = responseCode == HttpURLConnection.HTTP_PARTIAL && partial.exists()
                if (!append) {
                    partial.delete()
                    digest?.reset()
                }
                val existing = if (append) partial.length() else 0L
                val contentLength = connection!!.contentLengthLong.takeIf { it > 0 }
                val total = contentLength?.let { it + existing }
                if (contentLength != null) {
                    val margin = 256L * 1024 * 1024
                    val free = StatFs(folder.path).availableBytes
                    if (free < contentLength + margin) {
                        throw IllegalStateException("Not enough free storage: about ${(contentLength + margin - free) / (1024 * 1024)} MB more space is needed.")
                    }
                }
                connection!!.inputStream.use { input ->
                    FileOutputStream(partial, append).buffered(256 * 1024).use { output ->
                        val buffer = ByteArray(256 * 1024)
                        var received = existing
                        var speedWindowBytes = 0L
                        var speedWindowStart = System.currentTimeMillis()
                        var lastUpdate = speedWindowStart
                        while (true) {
                            currentCoroutineContext().ensureActive()
                            val count = input.read(buffer)
                            if (count < 0) break
                            output.write(buffer, 0, count)
                            digest?.update(buffer, 0, count)
                            received += count
                            speedWindowBytes += count
                            val now = System.currentTimeMillis()
                            if (now - lastUpdate >= 700) {
                                val speed = (speedWindowBytes * 1000 / (now - speedWindowStart).coerceAtLeast(1)).toInt()
                                publish("progress", received, total, speed)
                                val percent = if (total == null) 0 else ((received * 100 / total).toInt()).coerceIn(0, 100)
                                notificationManager.notify(NOTIFICATION_ID, buildNotification("$modelName · ${formatRate(speed)}", percent, total != null))
                                speedWindowBytes = 0
                                speedWindowStart = now
                                lastUpdate = now
                            }
                        }
                        output.flush()
                        if (total != null && received != total) throw IllegalStateException("Download incomplete. Retry to resume it.")
                        val completeLength = partial.length()
                        if (completeLength < 1024L * 1024L) throw IllegalStateException("Downloaded file is too small to be a model.")
                        if (digest != null && expectedSha != null) {
                            val actual = digest.digest().joinToString("") { "%02x".format(it) }
                            if (!actual.equals(expectedSha, ignoreCase = true)) {
                                partial.delete()
                                throw IllegalStateException("The downloaded file is corrupted (checksum mismatch). Please download it again.")
                            }
                        }
                    }
                }
                if (destination.exists()) destination.delete()
                if (!partial.renameTo(destination)) throw IllegalStateException("Could not finalize the model file.")
                publish("completed", destination.length(), destination.length(), 0)
            }
            notificationManager.notify(NOTIFICATION_ID, buildCompletedNotification())
            stopForeground(STOP_FOREGROUND_REMOVE)
            stopSelf(startId)
        } catch (cancelled: CancellationException) {
            publish("cancelled", partial.length())
            notificationManager.notify(NOTIFICATION_ID, buildNotification("${modelName} download paused", 0, false))
            stopForeground(STOP_FOREGROUND_REMOVE)
            stopSelf(startId)
        } catch (error: Throwable) {
            publish("failed", partial.length(), message = error.message)
            notificationManager.notify(NOTIFICATION_ID, buildFailureNotification(error.message ?: "Unknown error"))
            stopForeground(STOP_FOREGROUND_REMOVE)
            stopSelf(startId)
        } finally {
            connection?.disconnect()
            isRunning = false
        }
    }

    /**
     * Reads the SHA-256 that Hugging Face publishes for large (LFS) files from the
     * redirect response. Returns null when it is not available; the download then
     * only gets the size checks.
     */
    private fun fetchExpectedSha256(): String? = runCatching {
        val head = (URL(downloadUrl).openConnection() as HttpURLConnection).apply {
            requestMethod = "HEAD"
            instanceFollowRedirects = false
            connectTimeout = 15_000
            readTimeout = 15_000
            if (!authToken.isNullOrBlank()) setRequestProperty("Authorization", "Bearer $authToken")
        }
        try {
            head.connect()
            val etag = (head.getHeaderField("X-Linked-ETag") ?: head.getHeaderField("ETag"))
                ?.trim()?.removePrefix("W/")?.trim('"')
            etag?.takeIf { Regex("^[0-9a-fA-F]{64}$").matches(it) }
        } finally {
            head.disconnect()
        }
    }.getOrNull()

    private fun publish(status: String, bytes: Long = 0, total: Long? = null, speed: Int = 0, message: String? = null) {
        val event = mapOf<String, Any?>("modelId" to modelId, "status" to status, "bytesDownloaded" to bytes, "totalBytes" to total, "bytesPerSecond" to speed, "message" to message)
        val prefs = getSharedPreferences(PREFS, MODE_PRIVATE).edit()
        // Only unfinished downloads are worth replaying after a restart. Finished ones are
        // visible through the installed-model list, and replaying them caused duplicate work.
        if (status == "completed" || status == "failed" || status == "cancelled") {
            prefs.remove("download_event_$modelId")
        } else {
            prefs.putString("download_event_$modelId", org.json.JSONObject(event).toString())
        }
        prefs.apply()
        DownloadProgressBus.emit(event)
    }

    private fun buildNotification(status: String, percent: Int, determinate: Boolean): Notification =
        NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(android.R.drawable.stat_sys_download)
            .setContentTitle("Downloading $modelName")
            .setContentText(status)
            .setOnlyAlertOnce(true)
            .setOngoing(true)
            .setProgress(100, percent, !determinate)
            .addAction(android.R.drawable.ic_menu_close_clear_cancel, "Cancel", cancelPendingIntent())
            .build()

    private fun buildFailureNotification(message: String): Notification = NotificationCompat.Builder(this, CHANNEL_ID)
        .setSmallIcon(android.R.drawable.stat_notify_error)
        .setContentTitle("$modelName download failed")
        .setContentText(message)
        .setAutoCancel(true)
        .build()

    private fun cancelPendingIntent(): android.app.PendingIntent {
        val cancelIntent = Intent(this, ModelDownloadService::class.java).setAction(ACTION_CANCEL)
        return android.app.PendingIntent.getService(this, 1, cancelIntent, android.app.PendingIntent.FLAG_UPDATE_CURRENT or android.app.PendingIntent.FLAG_IMMUTABLE)
    }

    private fun startForegroundCompat(notification: Notification) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) startForeground(NOTIFICATION_ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
        else startForeground(NOTIFICATION_ID, notification)
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            notificationManager.createNotificationChannel(NotificationChannel(CHANNEL_ID, getString(R.string.model_download_channel_name), NotificationManager.IMPORTANCE_LOW))
        }
    }

    private fun buildCompletedNotification(): Notification = NotificationCompat.Builder(this, CHANNEL_ID)
        .setSmallIcon(android.R.drawable.stat_sys_download_done)
        .setContentTitle("$modelName is ready")
        .setContentText("The model has been downloaded and is ready to use.")
        .setAutoCancel(true)
        .build()

    private fun formatRate(bytesPerSecond: Int): String = when {
        bytesPerSecond >= 1024 * 1024 -> "%.1f MB/s".format(bytesPerSecond / (1024.0 * 1024.0))
        bytesPerSecond >= 1024 -> "%.0f KB/s".format(bytesPerSecond / 1024.0)
        else -> "$bytesPerSecond B/s"
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onDestroy() {
        scope.cancel()
        super.onDestroy()
    }

    companion object {
        const val ACTION_START = "app.tutor.action.START_MODEL_DOWNLOAD"
        const val ACTION_CANCEL = "app.tutor.action.CANCEL_MODEL_DOWNLOAD"
        const val EXTRA_MODEL_ID = "modelId"
        const val EXTRA_MODEL_NAME = "modelName"
        const val EXTRA_URL = "url"
        const val EXTRA_TOKEN = "token"
        const val PREFS = "model_downloads"
        const val CHANNEL_ID = "model_downloads"
        const val NOTIFICATION_ID = 7101

        /** True while a download is actively running in this process. */
        @Volatile
        var isRunning: Boolean = false
        fun start(context: Context, modelId: String, modelName: String, url: String, token: String?) {
            val intent = Intent(context, ModelDownloadService::class.java).apply {
                action = ACTION_START
                putExtra(EXTRA_MODEL_ID, modelId)
                putExtra(EXTRA_MODEL_NAME, modelName)
                putExtra(EXTRA_URL, url)
                putExtra(EXTRA_TOKEN, token)
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) context.startForegroundService(intent) else context.startService(intent)
        }

        fun cancel(context: Context) {
            context.startService(Intent(context, ModelDownloadService::class.java).setAction(ACTION_CANCEL))
        }
    }
}
