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
import org.json.JSONArray
import java.util.Locale

/**
 * The daily notifications: the study reminder, a streak that ends tonight and a daily goal still
 * open. Each has its own switch and time. They run without Flutter and count over every learning
 * language. All but the goal stay quiet on a day something was already learned.
 *
 * The study reminder words itself after the time of day, and nudges once more before bed (NIGHT,
 * which has no switch of its own).
 */
class ReminderReceiver : BroadcastReceiver() {
    /** [prefix] keeps the due reminder on the keys it had before there were two. */
    enum class Kind(val prefix: String, val hour: Int, val target: String, val minute: Int = 0) {
        DUE("", 18, "flashcards"),
        STREAK("streak_", 20, "streak"),
        GOAL("goal_", 19, "streak"),
        NIGHT("night_", 21, "path", 30);

        /** The setting that turns this kind on. */
        val switch get() = if (this == NIGHT) "enabled" else "${prefix}enabled"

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
        if (!preferences(context).getBoolean(kind.switch, false)) return
        notifyIfNeeded(context, kind)
        schedule(context, kind)
    }

    private fun notifyIfNeeded(context: Context, kind: Kind) {
        val days = learningDays(context)
        val today = dayKey(Calendar.getInstance())
        if (kind != Kind.GOAL && days.any { today in it }) return
        val prefs = preferences(context)
        val streak = days.maxOfOrNull { streakUntilYesterday(it) } ?: 0
        // The streak reminder already asked tonight, and a late study reminder is itself the nudge.
        if (kind == Kind.NIGHT &&
            (prefs.getBoolean("streak_enabled", false) && streak > 0 || prefs.getInt("hour", Kind.DUE.hour) >= 21)
        ) return
        val count = when (kind) {
            Kind.GOAL -> xpLeft(context, today)
            Kind.DUE, Kind.NIGHT -> dueCards(context)
            Kind.STREAK -> streak
        }
        val daily = kind == Kind.DUE || kind == Kind.NIGHT
        // The study reminder comes with or without due cards.
        if (count == 0 && !daily) return
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val channelName = prefs.getString("${if (daily) "" else kind.prefix}title", "Tutor")
        val title = if (daily) dailyLine(prefs.getString("lines", null)) ?: channelName else channelName
        val text = prefs.getString(
            if (!daily) "${kind.prefix}body" else if (count > 0) "body" else "idle", ""
        )!!.replace("{count}", count.toString())
        val builder = if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(
                NotificationChannel(CHANNEL, channelName, NotificationManager.IMPORTANCE_DEFAULT)
            )
            Notification.Builder(context, CHANNEL)
        } else {
            @Suppress("DEPRECATION") Notification.Builder(context)
        }
        val launch = context.packageManager.getLaunchIntentForPackage(context.packageName)!!
            .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            // Without due cards there is nothing to review, so the path opens.
            .putExtra(EXTRA_OPEN, if (daily && count == 0) "path" else kind.target)
        val open = PendingIntent.getActivity(
            context, kind.ordinal, launch,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        manager.notify(
            NOTIFICATION_ID + kind.ordinal,
            builder.setSmallIcon(android.R.drawable.ic_popup_reminder)
                .setContentTitle(title)
                .setContentText(text)
                .setContentIntent(open)
                .setAutoCancel(true)
                .build()
        )
    }

    /** Two lines for each time of day, taken in turns from one day to the next. */
    private fun dailyLine(lines: String?): String? {
        val list = runCatching { JSONArray(lines) }.getOrNull() ?: return null
        val now = Calendar.getInstance()
        val part = when (now.get(Calendar.HOUR_OF_DAY)) {
            in 4..10 -> 0
            in 11..13 -> 1
            in 14..17 -> 2
            in 18..20 -> 3
            else -> 4
        }
        return list.optString(part * 2 + now.get(Calendar.DAY_OF_YEAR) % 2).ifEmpty { null }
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
            if (!prefs.getBoolean(kind.switch, false)) {
                alarms.cancel(pending)
                return
            }
            val next = Calendar.getInstance().apply {
                set(Calendar.HOUR_OF_DAY, prefs.getInt("${kind.prefix}hour", kind.hour))
                set(Calendar.MINUTE, prefs.getInt("${kind.prefix}minute", kind.minute))
                set(Calendar.SECOND, 0)
                if (timeInMillis <= System.currentTimeMillis()) add(Calendar.DAY_OF_MONTH, 1)
            }
            // Inexact on purpose: a few minutes do not matter and need no extra permission.
            alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next.timeInMillis, pending)
        }
    }
}
