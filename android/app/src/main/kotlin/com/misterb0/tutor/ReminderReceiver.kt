package com.misterb0.tutor

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.database.sqlite.SQLiteDatabase
import android.os.Build
import java.util.Calendar

/**
 * The daily "cards are due" notification. It runs without Flutter: once a day it counts the due
 * flashcards, stays quiet when there are none, and plans the next day.
 */
class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (!preferences(context).getBoolean("enabled", false)) return
        // A restart or an app update only needs the alarm to be set again.
        if (intent.action == null) notifyDue(context)
        schedule(context)
    }

    private fun notifyDue(context: Context) {
        val due = dueCards(context)
        if (due == 0) return
        val prefs = preferences(context)
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val builder = if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(
                NotificationChannel(CHANNEL, prefs.getString("title", "Tutor"), NotificationManager.IMPORTANCE_DEFAULT)
            )
            Notification.Builder(context, CHANNEL)
        } else {
            @Suppress("DEPRECATION") Notification.Builder(context)
        }
        val open = PendingIntent.getActivity(
            context, 0, context.packageManager.getLaunchIntentForPackage(context.packageName), PendingIntent.FLAG_IMMUTABLE
        )
        manager.notify(
            NOTIFICATION_ID,
            builder.setSmallIcon(android.R.drawable.ic_popup_reminder)
                .setContentTitle(prefs.getString("title", "Tutor"))
                .setContentText(prefs.getString("body", "{count}")!!.replace("{count}", due.toString()))
                .setContentIntent(open)
                .setAutoCancel(true)
                .build()
        )
    }

    private fun dueCards(context: Context): Int = runCatching {
        SQLiteDatabase.openDatabase(
            context.getDatabasePath("tutor_learning.db").path, null, SQLiteDatabase.OPEN_READWRITE
        ).use { db ->
            db.rawQuery(
                "SELECT COUNT(*) FROM flashcards WHERE due_at IS NULL OR due_at <= " + System.currentTimeMillis(), null
            ).use { if (it.moveToFirst()) it.getInt(0) else 0 }
        }
    }.getOrDefault(0)

    companion object {
        private const val CHANNEL = "study_reminder"
        private const val NOTIFICATION_ID = 7301

        fun preferences(context: Context) = context.getSharedPreferences("reminder", Context.MODE_PRIVATE)

        /** Sets the alarm for the next chosen time, or removes it when the reminder is off. */
        fun schedule(context: Context) {
            val prefs = preferences(context)
            val alarms = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            val pending = PendingIntent.getBroadcast(
                context, 0, Intent(context, ReminderReceiver::class.java),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
            )
            if (!prefs.getBoolean("enabled", false)) {
                alarms.cancel(pending)
                return
            }
            val next = Calendar.getInstance().apply {
                set(Calendar.HOUR_OF_DAY, prefs.getInt("hour", 18))
                set(Calendar.MINUTE, prefs.getInt("minute", 0))
                set(Calendar.SECOND, 0)
                if (timeInMillis <= System.currentTimeMillis()) add(Calendar.DAY_OF_MONTH, 1)
            }
            // Inexact on purpose: a few minutes do not matter and need no extra permission.
            alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next.timeInMillis, pending)
        }
    }
}
