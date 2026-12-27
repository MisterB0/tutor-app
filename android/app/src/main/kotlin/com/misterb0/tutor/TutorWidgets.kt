package com.misterb0.tutor

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.database.sqlite.SQLiteDatabase
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RadialGradient
import android.graphics.Rect
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.Typeface
import android.os.Build
import android.os.Bundle
import android.widget.RemoteViews
import androidx.core.graphics.PathParser
import org.json.JSONArray
import org.json.JSONObject
import java.util.Calendar
import java.util.Locale
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.min
import kotlin.math.sin

/**
 * The home screen widgets. Each is one picture drawn here, with clear touch areas on top, so
 * shapes, colours and transparency are free of what RemoteViews can style. They run without
 * Flutter: streak, XP and due cards come from the database, the rest the app left in [data].
 */
abstract class TutorWidget(private val kind: Kind) : AppWidgetProvider() {
    enum class Kind(val width: Int, val height: Int) {
        TODAY(160, 160), CHARACTER(160, 160), SHORTCUTS(320, 80), PATH(320, 80)
    }

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        ids.forEach { update(context, manager, it, kind) }
    }

    override fun onAppWidgetOptionsChanged(
        context: Context, manager: AppWidgetManager, id: Int, newOptions: Bundle
    ) = update(context, manager, id, kind)

    override fun onDeleted(context: Context, ids: IntArray) {
        val edit = preferences(context).edit()
        ids.forEach { edit.remove("w$it") }
        edit.apply()
    }

    companion object {
        private val providers = mapOf(
            Kind.TODAY to TodayWidget::class.java,
            Kind.CHARACTER to CharacterWidget::class.java,
            Kind.SHORTCUTS to ShortcutsWidget::class.java,
            Kind.PATH to PathWidget::class.java,
        )

        fun preferences(context: Context) = context.getSharedPreferences("widgets", Context.MODE_PRIVATE)

        fun data(context: Context): JSONObject =
            runCatching { JSONObject(preferences(context).getString("data", "{}")!!) }.getOrDefault(JSONObject())

        fun config(context: Context, id: Int): JSONObject =
            runCatching { JSONObject(preferences(context).getString("w$id", "{}")!!) }.getOrDefault(JSONObject())

        fun kindOf(context: Context, id: Int): Kind? {
            val name = AppWidgetManager.getInstance(context).getAppWidgetInfo(id)?.provider ?: return null
            if (name.packageName != context.packageName) return null
            return providers.entries.firstOrNull { it.value.name == name.className }?.key
        }

        fun updateAll(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            providers.forEach { (kind, provider) ->
                manager.getAppWidgetIds(ComponentName(context, provider))
                    .forEach { update(context, manager, it, kind) }
            }
        }

        /** The widget's size in dp, as the launcher reports it for portrait. */
        fun size(manager: AppWidgetManager, id: Int, kind: Kind): Pair<Int, Int> {
            val options = manager.getAppWidgetOptions(id)
            val width = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH)
            val height = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT)
            return (if (width > 0) width else kind.width) to (if (height > 0) height else kind.height)
        }

        fun update(context: Context, manager: AppWidgetManager, id: Int, kind: Kind) {
            // A widget must never take the app down with it.
            runCatching {
                val (width, height) = size(manager, id, kind)
                val art = WidgetArt(context, kind, config(context, id), width, height)
                val bitmap = art.draw()
                val wide = kind == Kind.TODAY && art.wide
                val views = RemoteViews(
                    context.packageName,
                    when {
                        kind == Kind.SHORTCUTS -> R.layout.widget_shortcuts
                        wide -> R.layout.widget_today_wide
                        else -> R.layout.widget_one
                    }
                )
                views.setImageViewBitmap(R.id.art, bitmap)
                views.setContentDescription(R.id.art, art.description)
                val targets = when {
                    kind == Kind.SHORTCUTS -> listOf("chat", "path", "flashcards", "dictionary")
                    wide -> listOf("streak", "flashcards")
                    kind == Kind.TODAY -> listOf("streak")
                    kind == Kind.PATH -> listOf("lesson")
                    else -> listOf(if (art.hasLetters) "kana" else "dictionary")
                }
                val buttons = listOf(R.id.b0, R.id.b1, R.id.b2, R.id.b3)
                targets.forEachIndexed { index, target ->
                    views.setOnClickPendingIntent(buttons[index], open(context, target))
                }
                if (kind == Kind.SHORTCUTS) {
                    targets.forEachIndexed { index, target ->
                        views.setContentDescription(buttons[index], art.label(target))
                    }
                }
                manager.updateAppWidget(id, views)
            }.onFailure { CrashLog.add(context, "Widget $kind: $it") }
        }

        private val TARGETS = listOf("chat", "path", "flashcards", "dictionary", "streak", "lesson", "kana")

        private fun open(context: Context, target: String): PendingIntent {
            // The launcher entry, as a notification does: it changes with the theme, so the
            // widgets are redrawn whenever it may have.
            val intent = context.packageManager.getLaunchIntentForPackage(context.packageName)!!
                .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
                .putExtra(ReminderReceiver.EXTRA_OPEN, target)
            return PendingIntent.getActivity(
                context, 100 + TARGETS.indexOf(target), intent,
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
            )
        }
    }
}

class TodayWidget : TutorWidget(Kind.TODAY)
class CharacterWidget : TutorWidget(Kind.CHARACTER)
class ShortcutsWidget : TutorWidget(Kind.SHORTCUTS)
class PathWidget : TutorWidget(Kind.PATH)

/** The colours one widget draws with: the app's theme, another preset or the learner's own. */
class WidgetColors(context: Context, data: JSONObject, config: JSONObject) {
    val own: Boolean
    val tile: Int
    val ink: Int
    val primary: Int
    val onPrimary: Int
    val secondary: Int
    val onSecondary: Int
    val track: Int
    val accent: Int

    init {
        val design = config.optString("design", "app")
        own = design == "own"
        if (own) {
            tile = config.optInt("bg", DEFAULT[0])
            ink = config.optInt("text", DEFAULT[1])
            primary = config.optInt("accent", DEFAULT[2])
            onPrimary = if (Color.luminance(primary) > 0.45f) Color.BLACK else Color.WHITE
            secondary = blend(primary, tile, 0.55f)
            onSecondary = ink
            track = blend(primary, tile, 0.75f)
            accent = blend(primary, Color.WHITE, 0.4f)
        } else {
            val dark = when (config.optString("brightness").ifEmpty { data.optString("appearance") }) {
                "dark" -> true
                "light" -> false
                else -> context.resources.configuration.uiMode and
                    Configuration.UI_MODE_NIGHT_MASK == Configuration.UI_MODE_NIGHT_YES
            }
            val wanted = if (design == "app") data.optString("theme") else design
            val themes = data.optJSONArray("themes") ?: JSONArray()
            val theme = (0 until themes.length()).map { themes.getJSONObject(it) }
                .firstOrNull { it.optString("id") == wanted }
            val list = theme?.optJSONArray(if (dark) "dark" else "light")
            val c = IntArray(8) { list?.optLong(it)?.toInt() ?: DEFAULT[it] }
            tile = c[0]; ink = c[1]; primary = c[2]; onPrimary = c[3]
            secondary = c[4]; onSecondary = c[5]; track = c[6]; accent = c[7]
        }
    }

    companion object {
        /** Sakura light, until the app has been opened once. */
        val DEFAULT = intArrayOf(
            0xFFF7F1FF.toInt(), 0xFF21005D.toInt(), 0xFF6750A4.toInt(), 0xFFFFFFFF.toInt(),
            0xFFC19AFF.toInt(), 0xFF21005D.toInt(), 0xFFD9C8F7.toInt(), 0xFFFF9BD2.toInt(),
        )

        fun blend(a: Int, b: Int, towardsB: Float): Int {
            fun mix(x: Int, y: Int) = (x + (y - x) * towardsB).toInt()
            return Color.rgb(
                mix(Color.red(a), Color.red(b)),
                mix(Color.green(a), Color.green(b)),
                mix(Color.blue(a), Color.blue(b)),
            )
        }
    }
}

/** Draws one widget, in dp. */
class WidgetArt(
    private val context: Context,
    private val kind: TutorWidget.Kind,
    config: JSONObject,
    private val width: Int,
    private val height: Int,
) {
    private val data = TutorWidget.data(context)
    private val colors = WidgetColors(context, data, config)
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG)
    private lateinit var canvas: Canvas

    /** How solid the background is; shapes and buttons stay a bit more solid. */
    private val solid = 1f - config.optInt("transparency", 0).coerceIn(0, 100) / 100f
    private val shapeSolid = solid + (1 - solid) * 0.45f

    val wide = width > height * 1.35f
    val hasLetters = data.optString("db").let { it == "tutor_learning.db" || it.endsWith("_ko.db") }
    var description = "Tutor"
        private set

    private fun text(key: String): String = data.optJSONObject("texts")?.optString(key)?.ifEmpty { null } ?: key

    fun label(target: String) = text(
        when (target) {
            "chat" -> "Chat"
            "path" -> "Learning path"
            "flashcards" -> "Flashcards"
            else -> "Dictionary"
        }
    )

    fun draw(): Bitmap {
        val scale = min(context.resources.displayMetrics.density, 1080f / maxOf(width, height))
        val bitmap = Bitmap.createBitmap((width * scale).toInt(), (height * scale).toInt(), Bitmap.Config.ARGB_8888)
        canvas = Canvas(bitmap)
        canvas.scale(scale, scale)
        when (kind) {
            TutorWidget.Kind.TODAY -> today()
            TutorWidget.Kind.CHARACTER -> character()
            TutorWidget.Kind.SHORTCUTS -> shortcuts()
            TutorWidget.Kind.PATH -> path()
        }
        return bitmap
    }

    private fun alpha(color: Int, amount: Float) =
        Color.argb((Color.alpha(color) * amount).toInt(), Color.red(color), Color.green(color), Color.blue(color))

    private fun fill(color: Int): Paint = paint.apply {
        style = Paint.Style.FILL
        shader = null
        this.color = color
    }

    /** The surface of a widget, with the same corners everywhere. */
    private fun card(rect: RectF, color: Int) {
        canvas.drawRoundRect(rect, CORNER, CORNER, fill(alpha(color, solid)))
    }

    /** Square widgets use the largest square of their cell, so two of them match. */
    private fun square(): RectF {
        val side = min(width, height).toFloat()
        return RectF((width - side) / 2, (height - side) / 2, (width + side) / 2, (height + side) / 2)
    }

    /** Rows keep one height, however tall the launcher makes its cells. */
    private fun row(tallest: Int): RectF {
        val tall = min(height, tallest).toFloat()
        return RectF(0f, (height - tall) / 2, width.toFloat(), (height + tall) / 2)
    }

    private fun pill(rect: RectF, radius: Float, color: Int) {
        canvas.drawRoundRect(rect, radius, radius, fill(alpha(color, shapeSolid)))
    }

    /** Sets the paint for one line, made smaller until it fits. */
    private fun font(value: String, size: Float, weight: Int, room: Float) {
        paint.shader = null
        paint.style = Paint.Style.FILL
        paint.typeface = if (Build.VERSION.SDK_INT >= 28) {
            Typeface.create(Typeface.DEFAULT, weight, false)
        } else if (weight >= 600) Typeface.DEFAULT_BOLD else Typeface.DEFAULT
        paint.textSize = size
        val measured = paint.measureText(value)
        if (measured > room) paint.textSize = size * room / measured
    }

    private fun write(
        value: String, x: Float, baseline: Float, size: Float, color: Int,
        weight: Int, room: Float, align: Paint.Align = Paint.Align.LEFT,
    ) {
        font(value, size, weight, room)
        paint.color = color
        paint.textAlign = align
        canvas.drawText(value, x, baseline, paint)
    }

    /** Height of the glyphs themselves, which is what looks centred, not the line box. */
    private fun inkOf(value: String, size: Float, weight: Int, room: Float): Rect {
        font(value, size, weight, room)
        return Rect().also { paint.getTextBounds(value, 0, value.length, it) }
    }

    private fun icon(path: String, x: Float, y: Float, size: Float, color: Int, stroke: Boolean = true) {
        val shape = PathParser.createPathFromPathData(path)
        canvas.save()
        canvas.translate(x - size / 2, y - size / 2)
        canvas.scale(size / 24, size / 24)
        fill(color)
        if (stroke) {
            paint.style = Paint.Style.STROKE
            paint.strokeWidth = 2.2f
            paint.strokeCap = Paint.Cap.ROUND
            paint.strokeJoin = Paint.Join.ROUND
        }
        canvas.drawPath(shape, paint)
        canvas.restore()
    }

    /** A circle with [lobes] soft waves in its edge, the M3 "cookie" shapes. */
    private fun cookie(x: Float, y: Float, radius: Float, lobes: Int, depth: Float, color: Int) {
        val shape = Path()
        for (step in 0..360) {
            val angle = step * PI / 180
            val r = radius * (1 - depth + depth * cos(lobes * angle))
            val px = (x + r * sin(angle)).toFloat()
            val py = (y - r * cos(angle)).toFloat()
            if (step == 0) shape.moveTo(px, py) else shape.lineTo(px, py)
        }
        shape.close()
        canvas.drawPath(shape, fill(alpha(color, shapeSolid)))
    }

    /** The wavy progress ring: the reached part in [on], the rest as a plain track. */
    private fun ring(x: Float, y: Float, radius: Float, progress: Float, on: Int, off: Int) {
        paint.shader = null
        paint.style = Paint.Style.STROKE
        paint.strokeWidth = radius * 0.14f
        paint.strokeCap = Paint.Cap.ROUND
        val gap = if (progress > 0) 14f else 0f
        paint.color = alpha(off, shapeSolid)
        val rest = 360 * (1 - progress) - 2 * gap
        if (rest > 0) {
            val oval = RectF(x - radius, y - radius, x + radius, y + radius)
            canvas.drawArc(oval, -90 + 360 * progress + gap, rest, false, paint)
        }
        if (progress <= 0) return
        paint.color = on
        val wave = Path()
        val end = (360 * progress).toInt()
        for (step in 0..end) {
            val angle = step * PI / 180
            val r = radius * (1 + 0.035f * sin(12 * angle))
            val px = (x + r * sin(angle)).toFloat()
            val py = (y - r * cos(angle)).toFloat()
            if (step == 0) wave.moveTo(px, py) else wave.lineTo(px, py)
        }
        canvas.drawPath(wave, paint)
    }

    private fun today() {
        val today = readToday()
        val met = today.xp >= today.goal
        val progress = (today.xp.toFloat() / today.goal).coerceIn(0f, 1f)
        val xpLine = text("{xp} of {goal} XP").replace("{xp}", "${today.xp}").replace("{goal}", "${today.goal}")
        description = "${today.streak} · $xpLine"

        val surface = if (wide) row(184) else square()
        val color = if (colors.own || wide) colors.tile else if (met) colors.primary else colors.secondary
        card(surface, color)

        val y = surface.centerY()
        val box = if (wide) min(surface.height() - 2 * PAD, width * 0.4f) else surface.width() - 2 * PAD
        val x = if (wide) surface.left + PAD + box / 2 else surface.centerX()
        val radius = box / 2 * 0.94f

        if (met) {
            // The only light there is: the goal is reached.
            val glow = box / 2 + PAD
            paint.style = Paint.Style.FILL
            paint.shader = RadialGradient(
                x, y, glow, intArrayOf(colors.accent, alpha(colors.accent, 0.5f), alpha(colors.accent, 0f)),
                floatArrayOf(0f, 0.75f, 1f), Shader.TileMode.CLAMP,
            )
            paint.color = Color.BLACK
            canvas.drawCircle(x, y, glow, paint)
            cookie(x, y, radius, 12, 0.06f, colors.accent)
        } else {
            ring(x, y, radius, progress, colors.primary, colors.track)
        }

        // Flame and number, centred together.
        val ink = if (met) darkOrLight(colors.accent) else if (wide || colors.own) colors.ink else colors.onSecondary
        val number = "${today.streak}"
        val digits = inkOf(number, radius * 0.72f, 900, radius * 1.3f)
        val flame = radius * 0.4f
        val gap = radius * 0.1f
        val top = y - (flame + gap + digits.height()) / 2
        icon(FLAME, x, top + flame / 2, flame, ink, stroke = false)
        write(number, x, top + flame + gap - digits.top, radius * 0.72f, ink, 900, radius * 1.3f, Paint.Align.CENTER)

        if (!wide) return
        val left = surface.left + PAD + box + PAD
        val room = surface.right - PAD - left
        val headline = text(
            when {
                met -> "Daily goal reached"
                Calendar.getInstance().get(Calendar.HOUR_OF_DAY) >= 18 -> "One more lesson before bed?"
                else -> "Daily goal"
            }
        )
        val lines = wrap(headline, room, 17f)
        val button = min(40f, surface.height() * 0.28f)
        var line = y - (lines.size * 21 + 19 + 10 + button) / 2
        lines.forEach {
            write(it, left, line + 16, 17f, colors.ink, 800, room)
            line += 21
        }
        write(xpLine, left, line + 14, 13f, colors.ink, 400, room)
        val rect = RectF(left, line + 29, left + room, line + 29 + button)
        pill(rect, button / 2, colors.primary)
        val cards = text("{count} cards").replace("{count}", "${today.due}")
        centred(cards, rect.centerX(), rect.centerY(), 14f, colors.onPrimary, 700, rect.width() - 24)
    }

    private fun centred(value: String, x: Float, y: Float, size: Float, color: Int, weight: Int, room: Float) {
        val ink = inkOf(value, size, weight, room)
        write(value, x, y - ink.exactCenterY(), size, color, weight, room, Paint.Align.CENTER)
    }

    private fun darkOrLight(on: Int) = if (Color.luminance(on) > 0.4f) 0xFF21005D.toInt() else Color.WHITE

    /** At most two lines, broken at spaces; languages without them shrink instead. */
    private fun wrap(value: String, room: Float, size: Float): List<String> {
        paint.textSize = size
        paint.typeface = Typeface.DEFAULT_BOLD
        if (paint.measureText(value) <= room) return listOf(value)
        var split = -1
        for (i in value.indices) {
            if (value[i] == ' ' && (split < 0 || paint.measureText(value, 0, i) <= room)) split = i
        }
        return if (split < 0) listOf(value) else listOf(value.substring(0, split), value.substring(split + 1))
    }

    private fun character() {
        val characters = data.optJSONArray("characters")
        val day = Calendar.getInstance()
        val index = day.get(Calendar.YEAR) * 366 + day.get(Calendar.DAY_OF_YEAR)
        val entry = characters?.takeIf { it.length() > 0 }?.optString(index % characters.length()) ?: "学\t"
        val char = entry.substringBefore('\t')
        val meaning = entry.substringAfter('\t', "")
        description = "$char $meaning"

        val surface = square()
        val x = surface.centerX()
        val y = surface.centerY()
        val radius = surface.width() / 2
        // Another shape every day.
        val (lobes, depth) = SHAPES[index % SHAPES.size]
        cookie(x, y, radius, lobes, depth, colors.primary)

        // Character and meaning, centred together inside the shape.
        val room = radius * 1.25f
        val glyph = inkOf(char, radius * 0.76f, 700, room)
        if (meaning.isEmpty()) {
            centred(char, x, y, radius * 0.76f, colors.onPrimary, 700, room)
            return
        }
        val size = radius * 0.17f
        val below = inkOf(meaning, size, 700, room)
        val gap = radius * 0.12f
        val top = y - (glyph.height() + gap + below.height()) / 2
        write(char, x, top - glyph.top, radius * 0.76f, colors.onPrimary, 700, room, Paint.Align.CENTER)
        write(meaning, x, top + glyph.height() + gap - below.top, size, colors.onPrimary, 700, room, Paint.Align.CENTER)
    }

    private fun shortcuts() {
        description = "Tutor"
        val surface = row(ROW)
        card(surface, colors.tile)
        val inner = RectF(surface).apply { inset(PAD, PAD) }
        val unit = (inner.width() - 3 * GAP) / 312f
        var left = inner.left
        listOf(CHAT, PATH, CARDS, BOOK).forEachIndexed { index, shape ->
            val first = index == 0
            val w = unit * if (first) 120 else 64
            val rect = RectF(left, inner.top, left + w, inner.bottom)
            val ink = if (first) colors.onPrimary else colors.onSecondary
            // Nested corners: the card's radius less the padding.
            pill(rect, if (first) rect.height() / 2 else CORNER - PAD, if (first) colors.primary else colors.secondary)
            if (first) {
                val label = text("Chat")
                val room = w - 22 - 6 - 20
                font(label, 15f, 700, room)
                val size = paint.textSize
                val start = rect.centerX() - (22 + 6 + paint.measureText(label)) / 2
                icon(shape, start + 11, rect.centerY(), 22f, ink)
                val bounds = inkOf(label, size, 700, room)
                write(label, start + 28, rect.centerY() - bounds.exactCenterY(), size, ink, 700, room)
            } else {
                icon(shape, rect.centerX(), rect.centerY(), 24f, ink)
            }
            left += w + GAP
        }
    }

    private fun path() {
        val lesson = data.optJSONObject("lesson")
        val title = lesson?.optString("title") ?: text("Learning path")
        val line = lesson?.let {
            text("Lesson {index} of {total}")
                .replace("{index}", "${it.optInt("index")}").replace("{total}", "${it.optInt("total")}")
        }
        description = listOfNotNull(title, line).joinToString(", ")
        val surface = row(ROW)
        card(surface, if (colors.own) colors.tile else colors.secondary)
        val ink = if (colors.own) colors.ink else colors.onSecondary
        val inner = RectF(surface).apply { inset(PAD, PAD) }

        val y = inner.centerY()
        val radius = inner.height() / 2
        cookie(inner.left + radius, y, radius, 9, 0.06f, if (colors.own) colors.secondary else colors.tile)
        centred(lesson?.optString("glyph") ?: "学", inner.left + radius, y, radius * 0.95f, colors.ink, 800, radius * 1.3f)

        val button = RectF(inner.right - inner.height() * 1.15f, inner.top, inner.right, inner.bottom)
        pill(button, radius, colors.primary)
        icon(PLAY, button.centerX() + 1, y, 24f, colors.onPrimary, stroke = false)

        val left = inner.left + 2 * radius + PAD
        val room = button.left - PAD - left
        write(title, left, if (line == null) y + 6 else y - 3, 17f, ink, 800, room)
        if (line != null) write(line, left, y + 16, 13f, ink, 400, room)
    }

    private class Today(val streak: Int, val xp: Int, val goal: Int, val due: Int)

    /** Of the language the app is set to, counted as the app does. */
    private fun readToday(): Today {
        fun <T> read(name: String, query: (SQLiteDatabase) -> T): T? = runCatching {
            val file = context.getDatabasePath(name)
            if (!file.exists()) return null
            SQLiteDatabase.openDatabase(file.path, null, SQLiteDatabase.OPEN_READWRITE).use(query)
        }.getOrNull()

        fun key(day: Calendar) = String.format(
            Locale.ROOT, "%04d-%02d-%02d",
            day.get(Calendar.YEAR), day.get(Calendar.MONTH) + 1, day.get(Calendar.DAY_OF_MONTH)
        )

        // The goal is a setting of the app, so only the first database has it.
        val goal = read("tutor_learning.db") { db ->
            db.rawQuery("SELECT value FROM app_settings WHERE key = 'daily_goal'", null)
                .use { if (it.moveToFirst()) it.getString(0).toIntOrNull() else null }
        }?.takeIf { it > 0 } ?: 30

        val name = data.optString("db").ifEmpty { "tutor_learning.db" }
        return read(name) { db ->
            val days = db.rawQuery("SELECT day FROM learning_days", null).use { rows ->
                buildSet { while (rows.moveToNext()) add(rows.getString(0)) }
            }
            val day = Calendar.getInstance()
            val todayKey = key(day)
            if (todayKey !in days) day.add(Calendar.DAY_OF_MONTH, -1)
            var streak = 0
            while (key(day) in days) {
                streak++
                day.add(Calendar.DAY_OF_MONTH, -1)
            }
            val xp = db.rawQuery("SELECT xp FROM xp_days WHERE day = ?", arrayOf(todayKey))
                .use { if (it.moveToFirst()) it.getInt(0) else 0 }
            val due = db.rawQuery(
                "SELECT COUNT(*) FROM flashcards WHERE due_at IS NULL OR due_at <= " + System.currentTimeMillis(),
                null
            ).use { if (it.moveToFirst()) it.getInt(0) else 0 }
            Today(streak, xp, goal, due)
        } ?: Today(0, 0, goal, 0)
    }

    private companion object {
        /** One spacing system for all widgets, in dp. */
        const val CORNER = 28f
        const val PAD = 12f
        const val GAP = 8f
        const val ROW = 84
        val SHAPES = listOf(12 to 0.05f, 9 to 0.07f, 4 to 0.08f, 7 to 0.06f, 16 to 0.035f)
        const val FLAME = "M10.37 4.06C9.67 4.57 5 8.16 5 14a7 7 0 0 0 6.92 7A4 4 0 0 1 8 17c0-2.6 2.3-4.6 3.46-5.59a.87.87 0 0 1 1.08 0C13.7 12.4 16 14.4 16 17a4 4 0 0 1-3.92 4A7 7 0 0 0 19 14c0-4.24-2.9-6.56-3.42-6.94a.14.14 0 0 0-.16 0c-.21.16-.79.62-1.42 1.39a.16.16 0 0 1-.26-.03C12.56 5.92 10.92 4.41 10.54 4.07a.14.14 0 0 0-.17-.01Z"
        const val CHAT = "M12 20H6a2 2 0 0 1-2-2v-6a8 8 0 1 1 8 8Z"
        const val CARDS = "M5 8h10a2 2 0 0 1 2 2v9a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-9a2 2 0 0 1 2-2ZM8 4h11a2 2 0 0 1 2 2v10"
        const val BOOK = "M12 6v14M12 6c-1-1.5-3-2-8-2v14c5 0 7 .5 8 2 1-1.5 3-2 8-2V4c-5 0-7 .5-8 2"
        const val PATH = "M6 16a3 3 0 1 0 0 6 3 3 0 0 0 0-6ZM18 2a3 3 0 1 0 0 6 3 3 0 0 0 0-6ZM9 19h8a3.5 3.5 0 0 0 0-7H7a3.5 3.5 0 0 1 0-7h8"
        const val PLAY = "M8 6v12l10-6Z"
    }
}
