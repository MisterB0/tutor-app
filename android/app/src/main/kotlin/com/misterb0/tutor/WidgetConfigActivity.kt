package com.misterb0.tutor

import android.app.Activity
import android.app.AlertDialog
import android.appwidget.AppWidgetManager
import android.content.Intent
import android.content.res.ColorStateList
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.ClipDrawable
import android.graphics.drawable.GradientDrawable
import android.graphics.drawable.LayerDrawable
import android.graphics.drawable.RippleDrawable
import android.os.Build
import android.os.Bundle
import android.text.InputFilter
import android.view.Gravity
import android.view.View
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.widget.EditText
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.SeekBar
import android.widget.TextView
import org.json.JSONObject

/**
 * The settings of one widget, in the app's colours: what it looks like on top, then design,
 * brightness, transparency and, for own colours, one set of swatches.
 */
class WidgetConfigActivity : Activity() {
    private var id = AppWidgetManager.INVALID_APPWIDGET_ID
    private lateinit var kind: TutorWidget.Kind
    private lateinit var config: JSONObject
    private lateinit var data: JSONObject
    private lateinit var app: WidgetColors
    private lateinit var preview: ImageView
    private lateinit var options: LinearLayout

    /** Which of the own colours the swatches change. */
    private var part = 0

    private val density by lazy { resources.displayMetrics.density }
    private fun dp(value: Int) = (value * density).toInt()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        id = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID)
        // Exported for the launcher, so only widgets of this app are accepted.
        kind = TutorWidget.kindOf(this, id) ?: return finish()
        setResult(RESULT_CANCELED, Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id))
        config = savedInstanceState?.getString("config")?.let(::JSONObject) ?: TutorWidget.config(this, id)
        part = savedInstanceState?.getInt("part") ?: 0
        data = TutorWidget.data(this)
        app = WidgetColors(this, data, JSONObject())
        title = text("Widget settings")
        barIcons()

        preview = ImageView(this).apply {
            setPadding(dp(20), dp(20), dp(20), dp(20))
            // Something colourful behind the widget shows what transparency does.
            background = rounded(0, 28).apply {
                orientation = GradientDrawable.Orientation.TL_BR
                colors = intArrayOf(0xFF2B2D42.toInt(), 0xFF8D99AE.toInt(), 0xFFEF8354.toInt())
            }
        }
        options = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        val save = pill(text("Save"), app.primary, app.onPrimary, 28).apply {
            textSize = 17f
            setOnClickListener { save() }
        }

        val page = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(16), dp(8), dp(16), dp(16))
            addView(preview, LinearLayout.LayoutParams(MATCH_PARENT, dp(184)))
            addView(ScrollView(context).apply {
                isVerticalScrollBarEnabled = false
                addView(options)
            }, LinearLayout.LayoutParams(MATCH_PARENT, 0, 1f))
            addView(save, LinearLayout.LayoutParams(MATCH_PARENT, dp(56)).apply { topMargin = dp(12) })
        }
        // The system bar insets replace the padding of the view that fits them, so it has none.
        setContentView(FrameLayout(this).apply {
            fitsSystemWindows = true
            setBackgroundColor(app.tile)
            addView(page)
        })
        build()
        redraw()
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        if (!::config.isInitialized) return
        outState.putString("config", config.toString())
        outState.putInt("part", part)
    }

    /** Dark icons in the system bars on a light page. */
    @Suppress("DEPRECATION")
    private fun barIcons() {
        window.decorView.setBackgroundColor(app.tile)
        if (Color.luminance(app.tile) < 0.5f) return
        window.decorView.systemUiVisibility =
            View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR or
                if (Build.VERSION.SDK_INT >= 26) View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR else 0
    }

    private fun text(key: String): String =
        data.optJSONObject("texts")?.optString(key)?.ifEmpty { null } ?: key

    private fun build() {
        options.removeAllViews()
        val design = config.optString("design", "app")

        section(text("Design")).addView(designs(design))

        if (design != "own") {
            val current = config.optString("brightness")
            section(text("Brightness")).addView(
                segments(listOf("Auto", text("Light"), text("Dark")), listOf("", "light", "dark").indexOf(current)) {
                    config.put("brightness", listOf("", "light", "dark")[it])
                    build()
                    redraw()
                }
            )
        } else {
            val own = section(text("Own colours"))
            own.addView(segments(PARTS.map { text(it.second) }, part) {
                part = it
                build()
            })
            own.addView(swatches())
        }

        val label = heading("")
        fun showPercent() {
            label.text = "${text("Transparency")}  ${config.optInt("transparency")} %"
        }
        showPercent()
        val see = card()
        see.addView(label)
        see.addView(SeekBar(this).apply {
            max = 100
            progress = config.optInt("transparency")
            contentDescription = text("Transparency")
            progressDrawable = track()
            thumb = rounded(app.primary, 3).apply { setSize(dp(6), dp(36)) }
            thumbOffset = 0
            splitTrack = false
            setPadding(dp(3), 0, dp(3), 0)
            setOnSeekBarChangeListener(object : SeekBar.OnSeekBarChangeListener {
                override fun onProgressChanged(bar: SeekBar?, value: Int, fromUser: Boolean) {
                    config.put("transparency", value)
                    showPercent()
                    redraw()
                }

                override fun onStartTrackingTouch(bar: SeekBar?) {}
                override fun onStopTrackingTouch(bar: SeekBar?) {}
            })
        }, LinearLayout.LayoutParams(MATCH_PARENT, dp(48)))
    }

    private fun rounded(color: Int, radius: Int) = GradientDrawable().apply {
        setColor(color)
        cornerRadius = dp(radius).toFloat()
    }

    private fun track() = LayerDrawable(
        arrayOf(rounded(app.track, 8), ClipDrawable(rounded(app.primary, 8), Gravity.START, ClipDrawable.HORIZONTAL))
    ).apply {
        setId(0, android.R.id.background)
        setId(1, android.R.id.progress)
        for (layer in 0..1) {
            setLayerHeight(layer, dp(16))
            setLayerGravity(layer, Gravity.CENTER_VERTICAL or Gravity.FILL_HORIZONTAL)
        }
    }

    /** One group of settings on its own surface. */
    private fun card() = LinearLayout(this).apply {
        orientation = LinearLayout.VERTICAL
        background = rounded(WidgetColors.blend(app.tile, app.track, 0.45f), 24)
        setPadding(dp(16), dp(14), dp(16), dp(14))
        options.addView(this, LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { topMargin = dp(12) })
    }

    private fun section(title: String) = card().apply { addView(heading(title)) }

    private fun heading(value: String) = TextView(this).apply {
        text = value
        textSize = 15f
        setTextColor(app.ink)
        typeface = Typeface.DEFAULT_BOLD
        setPadding(0, 0, 0, dp(10))
    }

    private fun pill(label: String, fill: Int, ink: Int, radius: Int) = TextView(this).apply {
        text = label
        textSize = 15f
        typeface = Typeface.DEFAULT_BOLD
        gravity = Gravity.CENTER
        maxLines = 1
        setTextColor(ink)
        background = RippleDrawable(ColorStateList.valueOf(0x33808080), rounded(fill, radius), null)
        isClickable = true
        isFocusable = true
    }

    /** A connected button group: the chosen one is round and filled, the others squarer. */
    private fun segments(labels: List<String>, chosen: Int, choose: (Int) -> Unit) = LinearLayout(this).apply {
        labels.forEachIndexed { index, label ->
            val on = index == chosen
            val button = pill(label, if (on) app.primary else app.tile, if (on) app.onPrimary else app.ink, if (on) 22 else 8)
            button.isSelected = on
            button.setOnClickListener { choose(index) }
            addView(button, LinearLayout.LayoutParams(0, dp(44), 1f).apply { if (index > 0) marginStart = dp(4) })
        }
    }

    /** Rows of [per] equally wide cells. */
    private fun grid(cells: List<View>, per: Int) = LinearLayout(this).apply {
        orientation = LinearLayout.VERTICAL
        cells.chunked(per).forEach { row ->
            addView(LinearLayout(context).apply {
                row.forEach { addView(it, LinearLayout.LayoutParams(0, WRAP_CONTENT, 1f)) }
                repeat(per - row.size) { addView(View(context), LinearLayout.LayoutParams(0, 0, 1f)) }
            })
        }
    }

    /** A round sample; the chosen one gets a ring. */
    private fun dot(fill: GradientDrawable, chosen: Boolean, name: String, mark: String, click: () -> Unit) =
        TextView(this).apply {
            fill.shape = GradientDrawable.OVAL
            val ring = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setStroke(dp(3), if (chosen) app.ink else Color.TRANSPARENT)
            }
            background = LayerDrawable(arrayOf(ring, fill)).apply { setLayerInset(1, dp(6), dp(6), dp(6), dp(6)) }
            text = mark
            gravity = Gravity.CENTER
            typeface = Typeface.DEFAULT_BOLD
            contentDescription = name
            isSelected = chosen
            setOnClickListener { click() }
        }

    private fun cell(view: View) = LinearLayout(this).apply {
        gravity = Gravity.CENTER
        addView(view, LinearLayout.LayoutParams(dp(52), dp(52)))
    }

    private fun designs(current: String): View {
        val themes = data.optJSONArray("themes")
        fun primary(design: String) = WidgetColors(this, data, JSONObject().put("design", design)).primary
        val choices = mutableListOf("app" to text("Like the app"))
        for (i in 0 until (themes?.length() ?: 0)) {
            val theme = themes!!.getJSONObject(i)
            // The app's custom theme is reached through "like the app".
            if (theme.optString("id") != "custom") choices += theme.optString("id") to theme.optString("name")
        }
        choices += "own" to text("Own colours")

        val dots = choices.map { (value, name) ->
            val fill = GradientDrawable()
            var mark = ""
            when (value) {
                "own" -> fill.apply {
                    gradientType = GradientDrawable.SWEEP_GRADIENT
                    colors = intArrayOf(Color.RED, Color.YELLOW, Color.GREEN, Color.CYAN, Color.BLUE, Color.MAGENTA, Color.RED)
                }
                "app" -> {
                    fill.setColor(primary("app"))
                    mark = "A"
                }
                else -> fill.setColor(primary(value))
            }
            val view = dot(fill, value == current, name, mark) {
                config.put("design", value)
                build()
                redraw()
            }
            view.setTextColor(app.onPrimary)
            cell(view)
        }
        return LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            addView(grid(dots, 5))
            addView(TextView(context).apply {
                text = choices.firstOrNull { it.first == current }?.second.orEmpty()
                textSize = 13f
                setTextColor(app.ink)
                gravity = Gravity.CENTER
                setPadding(0, dp(6), 0, 0)
            })
        }
    }

    private fun swatches(): View {
        val (key, name, fallback) = PARTS[part]
        val current = config.optInt(key, fallback)
        fun put(color: Int) {
            config.put(key, color)
            build()
            redraw()
        }
        fun hex(color: Int) = "#%06X".format(color and 0xFFFFFF)
        val dots = SWATCHES.map { color ->
            val fill = GradientDrawable().apply {
                setColor(color)
                setStroke(dp(1), 0x55808080)
            }
            cell(dot(fill, color == current, "${text(name)} ${hex(color)}", "") { put(color) })
        }
        // Any other colour, by its code.
        val any = current !in SWATCHES
        val more = dot(
            GradientDrawable().apply { setColor(if (any) current else app.tile) }, any, "#RRGGBB", "#"
        ) {
            val field = EditText(this).apply {
                setText(hex(current))
                filters = arrayOf(InputFilter.LengthFilter(7))
            }
            AlertDialog.Builder(this)
                .setTitle("#RRGGBB")
                .setView(field)
                .setPositiveButton(android.R.string.ok) { _, _ ->
                    val value = field.text.toString().trim().removePrefix("#")
                    val rgb = value.takeIf { it.length == 6 }?.toIntOrNull(16) ?: return@setPositiveButton
                    put(0xFF000000.toInt() or rgb)
                }
                .setNegativeButton(android.R.string.cancel, null)
                .show()
        }
        more.setTextColor(if (any && Color.luminance(current) < 0.45f) Color.WHITE else Color.BLACK)
        return grid(dots + cell(more), 6).apply { setPadding(0, dp(10), 0, 0) }
    }

    private fun redraw() {
        val (width, height) = TutorWidget.size(AppWidgetManager.getInstance(this), id, kind)
        preview.setImageBitmap(WidgetArt(this, kind, config, width, height).draw())
    }

    private fun save() {
        TutorWidget.preferences(this).edit().putString("w$id", config.toString()).apply()
        TutorWidget.update(this, AppWidgetManager.getInstance(this), id, kind)
        setResult(RESULT_OK, Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id))
        finish()
    }

    private companion object {
        /** The own colours: their key, their name and what they start as. */
        val PARTS = listOf(
            Triple("bg", "Background", WidgetColors.DEFAULT[0]),
            Triple("accent", "Accent", WidgetColors.DEFAULT[2]),
            Triple("text", "Text", WidgetColors.DEFAULT[1]),
        )
        val SWATCHES = listOf(
            0xFFFFFFFF.toInt(), 0xFF000000.toInt(), 0xFF1B1B1F.toInt(), 0xFFF7F1FF.toInt(),
            0xFF6750A4.toInt(), 0xFF3B47B2.toInt(), 0xFF2D4E2C.toInt(), 0xFFD71921.toInt(),
            0xFFF2A33C.toInt(), 0xFFFF9BD2.toInt(), 0xFF7FE3F5.toInt(),
        )
    }
}
