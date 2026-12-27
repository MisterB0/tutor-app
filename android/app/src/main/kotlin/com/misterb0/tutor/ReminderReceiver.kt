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
import java.util.Locale

/**
 * The daily notifications: cards that are due, a streak that ends tonight and a daily goal still
 * open. Each has its own switch and time. They run without Flutter and count over every learning
 * language; the first two stay quiet on a day something was already learned.
 */
class ReminderReceiver : BroadcastReceiver() {
    /** [prefix] keeps the due reminder on the keys it had before there were two. */
    enum class Kind(val prefix: String, val hour: Int, val target: String) {
        DUE("", 18, "flashcards"),
        STREAK("streak_", 20, "streak"),
        GOAL("goal_", 19, "streak");

        companion object {
            fun of(name: String?) = entries.firstOrNull { it.name.equals(name, ignoreCase = true) } ?: DUE
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        // A restart or an app update only needs the alarms to be set again.
        if (intent.action != null) {
            Kind.entries.forEach { schedule(context, it) }
            return
        }
        val kind = Kind.of(intent.getStringExtra("kind"))
        if (!preferences(context).getBoolean("${kind.prefix}enabled", false)) return
        notifyIfNeeded(context, kind)
        schedule(context, kind)
    }

    private fun notifyIfNeeded(context: Context, kind: Kind) {
        val days = learningDays(context)
        val today = dayKey(Calendar.getInstance())
        if (kind != Kind.GOAL && days.any { today in it }) return
        val count = when (kind) {
            Kind.GOAL -> xpLeft(context, today)
            Kind.DUE -> dueCards(context)
            Kind.STREAK -> days.maxOfOrNull { streakUntilYesterday(it) } ?: 0
        }
        if (count == 0) return
        val prefs = preferences(context)
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val title = prefs.getString("${kind.prefix}title", "Tutor")
        val builder = if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(
                NotificationChannel(CHANNEL, title, NotificationManager.IMPORTANCE_DEFAULT)
            )
            Notification.Builder(context, CHANNEL)
        } else {
            @Suppress("DEPRECATION") Notification.Builder(context)
        }
        val launch = context.packageManager.getLaunchIntentForPackage(context.packageName)!!
            .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            .putExtra(EXTRA_OPEN, kind.target)
        val open = PendingIntent.getActivity(
            context, kind.ordinal, launch,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        manager.notify(
            NOTIFICATION_ID + kind.ordinal,
            builder.setSmallIcon(android.R.drawable.ic_popup_reminder)
                .setContentTitle(title)
                .setContentText(prefs.getString("${kind.prefix}body", "{count}")!!.replace("{count}", count.toString()))
                .setContentIntent(open)
                .setAutoCancel(true)
                .build()
        )
    }

    /** One database per learning language; the first one keeps the old name. */
    private fun <T> fromEachDatabase(context: Context, read: (SQLiteDatabase) -> T): List<T> =
        context.getDatabasePath(DATABASE).parentFile
            ?.listFiles { file -> DATABASE_NAME.matches(file.name) }
            .orEmpty()
            .mapNotNull { file ->
                runCatching {
                    SQLiteDatabase.openDatabase(file.path, null, SQLiteDatabase.OPEN_READWRITE).use(read)
                }.getOrNull()
            }

    private fun dueCards(context: Context): Int = fromEachDatabase(context) { db ->
        db.rawQuery(
            "SELECT COUNT(*) FROM flashcards WHERE due_at IS NULL OR due_at <= " + System.currentTimeMillis(), null
        ).use { if (it.moveToFirst()) it.getInt(0) else 0 }
    }.sum()

    private fun learningDays(context: Context): List<Set<String>> = fromEachDatabase(context) { db ->
        db.rawQuery("SELECT day FROM learning_days", null).use { rows ->
            buildSet { while (rows.moveToNext()) add(rows.getString(0)) }
        }
    }

    /** Zero once one of the languages reached the goal. */
    private fun xpLeft(context: Context, today: String): Int {
        // The goal is a setting of the app, so only the first database has it.
        val goal = fromEachDatabase(context) { db ->
            db.rawQuery("SELECT value FROM app_settings WHERE key = 'daily_goal'", null)
                .use { if (it.moveToFirst()) it.getString(0).toIntOrNull() else null }
        }.firstNotNullOfOrNull { it } ?: DEFAULT_GOAL
        val earned = fromEachDatabase(context) { db ->
            db.rawQuery("SELECT xp FROM xp_days WHERE day = ?", arrayOf(today))
                .use { if (it.moveToFirst()) it.getInt(0) else 0 }
        }.maxOrNull() ?: 0
        return (goal - earned).coerceAtLeast(0)
    }

    private fun streakUntilYesterday(days: Set<String>): Int {
        val day = Calendar.getInstance()
        var length = 0
        while (true) {
            day.add(Calendar.DAY_OF_MONTH, -1)
            if (dayKey(day) !in days) return length
            length++
        }
    }

    /** The same `yyyy-MM-dd` key the app stores. */
    private fun dayKey(day: Calendar) = String.format(
        Locale.ROOT, "%04d-%02d-%02d",
        day.get(Calendar.YEAR), day.get(Calendar.MONTH) + 1, day.get(Calendar.DAY_OF_MONTH)
    )

    companion object {
        private const val CHANNEL = "study_reminder"
        private const val NOTIFICATION_ID = 7301
        private const val DEFAULT_GOAL = 30
        private const val DATABASE = "tutor_learning.db"
        private val DATABASE_NAME = Regex("tutor_learning(_[a-z]+)?\\.db")
        const val EXTRA_OPEN = "open"

        fun preferences(context: Context) = context.getSharedPreferences("reminder", Context.MODE_PRIVATE)

        /** Sets the alarm for the next chosen time, or removes it when the reminder is off. */
        fun schedule(context: Context, kind: Kind) {
            val prefs = preferences(context)
            val alarms = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            val pending = PendingIntent.getBroadcast(
                context, kind.ordinal,
                Intent(context, ReminderReceiver::class.java).putExtra("kind", kind.name.lowercase(Locale.ROOT)),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
            )
            if (!prefs.getBoolean("${kind.prefix}enabled", false)) {
                alarms.cancel(pending)
                return
            }
            val next = Calendar.getInstance().apply {
                set(Calendar.HOUR_OF_DAY, prefs.getInt("${kind.prefix}hour", kind.hour))
                set(Calendar.MINUTE, prefs.getInt("${kind.prefix}minute", 0))
                set(Calendar.SECOND, 0)
                if (timeInMillis <= System.currentTimeMillis()) add(Calendar.DAY_OF_MONTH, 1)
            }
            // Inexact on purpose: a few minutes do not matter and need no extra permission.
            alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next.timeInMillis, pending)
        }
    }
}
