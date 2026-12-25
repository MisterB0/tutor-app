package com.misterb0.tutor

import android.app.ActivityManager
import android.app.ApplicationExitInfo
import android.content.Context
import android.os.Build

/**
 * Remembers which model is in memory, so the next start can tell that Android
 * killed the app because of it and must not load it again.
 */
object MemoryGuard {
    private fun prefs(context: Context) = context.getSharedPreferences("memory_guard", Context.MODE_PRIVATE)

    // commit(): the process may die right after.
    fun loading(context: Context, modelId: String) {
        prefs(context).edit().putString("model", modelId).putBoolean("loading", true)
            .putLong("since", System.currentTimeMillis()).commit()
    }

    fun loaded(context: Context) {
        prefs(context).edit().putBoolean("loading", false).commit()
    }

    fun clear(context: Context) {
        prefs(context).edit().clear().commit()
    }

    /** The model that got the app killed last time, reported once. */
    fun killedModel(context: Context): String? {
        val prefs = prefs(context)
        val model = prefs.getString("model", null) ?: return null
        val loading = prefs.getBoolean("loading", false)
        if (Build.VERSION.SDK_INT < 30) {
            // No exit reasons: only a load that never finished counts.
            if (!loading) return null
            clear(context)
            return model
        }
        val exit = context.getSystemService(ActivityManager::class.java)
            .getHistoricalProcessExitReasons(context.packageName, 0, 1).firstOrNull() ?: return null
        // Older than the load: this process still holds the model.
        if (exit.timestamp < prefs.getLong("since", 0)) return null
        clear(context)
        // Kills in the background are normal and say nothing about the model.
        val outOfMemory = exit.reason == ApplicationExitInfo.REASON_LOW_MEMORY &&
            exit.importance <= ActivityManager.RunningAppProcessInfo.IMPORTANCE_FOREGROUND_SERVICE
        val diedLoading = loading && (exit.reason == ApplicationExitInfo.REASON_LOW_MEMORY ||
            exit.reason == ApplicationExitInfo.REASON_SIGNALED ||
            exit.reason == ApplicationExitInfo.REASON_CRASH_NATIVE)
        return model.takeIf { outOfMemory || diedLoading }
    }
}
