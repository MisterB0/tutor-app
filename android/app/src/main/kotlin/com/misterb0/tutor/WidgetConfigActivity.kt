package com.misterb0.tutor

import android.app.Activity
import android.appwidget.AppWidgetManager
import android.content.Intent
import android.graphics.Color
import android.graphics.drawable.GradientDrawable
import android.os.Bundle
import android.text.InputFilter
import android.view.View
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.widget.AdapterView
import android.widget.ArrayAdapter
import android.widget.Button
import android.widget.EditText
import android.widget.HorizontalScrollView
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.RadioButton
import android.widget.RadioGroup
import android.widget.ScrollView
import android.widget.SeekBar
import android.widget.Spinner
import android.widget.TextView
import org.json.JSONObject

/** The settings of one widget: design, brightness, transparency and own colours. */
class WidgetConfigActivity : Activity() {
    private var id = AppWidgetManager.INVALID_APPWIDGET_ID
    private lateinit var kind: TutorWidget.Kind
    private lateinit var config: JSONObject
    private lateinit var preview: ImageView
    private val density by lazy { resources.displayMetrics.density }
    private fun dp(value: Int) = (value * density).toInt()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        id = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID)
        // Exported for the launcher, so only widgets of this app are accepted.
        kind = TutorWidget.kindOf(this, id) ?: return finish()
        setResult(RESULT_CANCELED, Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id))
        config = savedInstanceState?.getString("config")?.let(::JSONObject) ?: TutorWidget.config(this, id)

        val data = TutorWidget.data(this)
        val texts = data.optJSONObject("texts")
        fun text(key: String) = texts?.optString(key)?.ifEmpty { null } ?: key
        title = text("Widget settings")

        val page = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(24), dp(16), dp(24), dp(24))
        }
        page.addView(heading(text("Widget settings"), 24f))

        // Something colourful behind the widget shows what transparency does.
        preview = ImageView(this).apply {
            setPadding(dp(16), dp(16), dp(16), dp(16))
            background = GradientDrawable(
                GradientDrawable.Orientation.TL_BR,
                intArrayOf(0xFF2B2D42.toInt(), 0xFF8D99AE.toInt(), 0xFFEF8354.toInt()),
            ).apply { cornerRadius = dp(24).toFloat() }
        }
        page.addView(preview, LinearLayout.LayoutParams(MATCH_PARENT, dp(200)))

        val themes = data.optJSONArray("themes")
        val designs = mutableListOf("app" to text("Like the app"))
        for (i in 0 until (themes?.length() ?: 0)) {
            val theme = themes!!.getJSONObject(i)
            // The app's custom theme is reached through "like the app".
            if (theme.optString("id") != "custom") designs += theme.optString("id") to theme.optString("name")
        }
        designs += "own" to text("Own colours")

        val brightness = RadioGroup(this).apply { orientation = RadioGroup.HORIZONTAL }
        val brightnessLabel = heading(text("Brightness"))
        val own = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        fun showSections() {
            val isOwn = config.optString("design") == "own"
            own.visibility = if (isOwn) View.VISIBLE else View.GONE
            brightness.visibility = if (isOwn) View.GONE else View.VISIBLE
            brightnessLabel.visibility = brightness.visibility
        }

        page.addView(heading(text("Design")))
        page.addView(Spinner(this).apply {
            adapter = ArrayAdapter(
                this@WidgetConfigActivity, android.R.layout.simple_spinner_dropdown_item, designs.map { it.second }
            )
            setSelection(designs.indexOfFirst { it.first == config.optString("design", "app") }.coerceAtLeast(0))
            onItemSelectedListener = object : AdapterView.OnItemSelectedListener {
                override fun onItemSelected(parent: AdapterView<*>?, view: View?, position: Int, row: Long) {
                    config.put("design", designs[position].first)
                    showSections()
                    redraw()
                }

                override fun onNothingSelected(parent: AdapterView<*>?) {}
            }
        })

        page.addView(brightnessLabel)
        listOf("" to "Like the app", "light" to "Light", "dark" to "Dark").forEach { (value, label) ->
            val button = RadioButton(this).apply {
                this.id = View.generateViewId()
                this.text = text(label)
                setPadding(0, 0, dp(12), 0)
            }
            brightness.addView(button)
            if (config.optString("brightness") == value) brightness.check(button.id)
            button.setOnClickListener {
                config.put("brightness", value)
                redraw()
            }
        }
        page.addView(HorizontalScrollView(this).apply { addView(brightness) })

        val percent = heading("")
        fun showPercent() {
            percent.text = "${text("Transparency")}: ${config.optInt("transparency")} %"
        }
        showPercent()
        page.addView(percent)
        page.addView(SeekBar(this).apply {
            max = 100
            progress = config.optInt("transparency")
            contentDescription = text("Transparency")
            setOnSeekBarChangeListener(object : SeekBar.OnSeekBarChangeListener {
                override fun onProgressChanged(bar: SeekBar?, value: Int, fromUser: Boolean) {
                    config.put("transparency", value)
                    showPercent()
                    redraw()
                }

                override fun onStartTrackingTouch(bar: SeekBar?) {}
                override fun onStopTrackingTouch(bar: SeekBar?) {}
            })
        })

        listOf(
            Triple("bg", "Background", WidgetColors.DEFAULT[0]),
            Triple("accent", "Accent", WidgetColors.DEFAULT[2]),
            Triple("text", "Text", WidgetColors.DEFAULT[1]),
        ).forEach { (key, label, fallback) -> colorRow(own, key, text(label), config.optInt(key, fallback)) }
        page.addView(own)
        showSections()

        page.addView(Button(this).apply {
            this.text = text("Save")
            setOnClickListener { save() }
        }, LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { topMargin = dp(16) })

        setContentView(ScrollView(this).apply {
            fitsSystemWindows = true
            addView(page)
        })
        redraw()
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        if (::config.isInitialized) outState.putString("config", config.toString())
    }

    private fun heading(value: String, size: Float = 16f) = TextView(this).apply {
        text = value
        textSize = size
        setPadding(0, dp(16), 0, dp(8))
    }

    /** A few ready colours and a field for any other as #RRGGBB. */
    private fun colorRow(parent: LinearLayout, key: String, label: String, current: Int) {
        parent.addView(heading(label))
        fun hex(color: Int) = "#%06X".format(color and 0xFFFFFF)
        val field = EditText(this).apply {
            setText(hex(current))
            filters = arrayOf(InputFilter.LengthFilter(7))
            contentDescription = label
        }
        val swatches = LinearLayout(this)
        SWATCHES.forEach { color ->
            val swatch = View(this).apply {
                background = GradientDrawable().apply {
                    shape = GradientDrawable.OVAL
                    setColor(color)
                    setStroke(dp(1), Color.GRAY)
                }
                contentDescription = "$label ${hex(color)}"
                setOnClickListener { field.setText(hex(color)) }
            }
            swatches.addView(swatch, LinearLayout.LayoutParams(dp(40), dp(40)).apply { marginEnd = dp(8) })
        }
        parent.addView(HorizontalScrollView(this).apply { addView(swatches) })
        field.addTextChangedListener(object : android.text.TextWatcher {
            override fun beforeTextChanged(s: CharSequence?, start: Int, count: Int, after: Int) {}
            override fun onTextChanged(s: CharSequence?, start: Int, before: Int, count: Int) {}
            override fun afterTextChanged(s: android.text.Editable?) {
                val value = s.toString().trim().removePrefix("#")
                val rgb = value.takeIf { it.length == 6 }?.toIntOrNull(16) ?: return
                config.put(key, 0xFF000000.toInt() or rgb)
                redraw()
            }
        })
        parent.addView(field, LinearLayout.LayoutParams(dp(140), WRAP_CONTENT))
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
        val SWATCHES = intArrayOf(
            0xFFFFFFFF.toInt(), 0xFF000000.toInt(), 0xFF1B1B1F.toInt(), 0xFFF7F1FF.toInt(),
            0xFF6750A4.toInt(), 0xFF3B47B2.toInt(), 0xFF2D4E2C.toInt(), 0xFFD71921.toInt(),
            0xFFFF9BD2.toInt(), 0xFFF2A33C.toInt(), 0xFFF2E37A.toInt(), 0xFF7FE3F5.toInt(),
        )
    }
}
