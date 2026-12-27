package com.kalas.tamiltypewriter

import android.content.Context
import android.content.res.Configuration
import android.graphics.Color
import android.graphics.drawable.GradientDrawable
import android.graphics.drawable.StateListDrawable
import android.os.Build
import android.util.TypedValue
import android.view.Gravity
import android.view.HapticFeedbackConstants
import android.view.MotionEvent
import android.view.View
import android.view.WindowInsets
import android.widget.LinearLayout
import android.widget.TextView
import org.json.JSONArray
import org.json.JSONObject

/** Touch keyboard. Which key sits where comes from "touch" in the layout file. */
class KeyboardView(context: Context, layoutJson: String, private val listener: Listener) : LinearLayout(context) {

    interface Listener {
        fun onCharacter(ch: Char)
        fun onBackspace()
        fun onEnter()
        fun onNextKeyboard()
        fun onKeyboardPicker()
    }

    private enum class Shift { OFF, ONCE, LOCKED }

    private val layers: JSONObject? = runCatching { JSONObject(layoutJson).getJSONObject("touch") }.getOrNull()
    private var engine: TypewriterEngine? = null
    private var showGlobe = true
    private var layer = "main"
    private var shift = Shift.OFF

    private val night = resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK == Configuration.UI_MODE_NIGHT_YES
    private val textColor = if (night) Color.WHITE else Color.rgb(0x1B, 0x1B, 0x1F)
    private val keyColor = if (night) Color.rgb(0x3A, 0x3B, 0x40) else Color.WHITE
    private val specialColor = if (night) Color.rgb(0x2A, 0x2B, 0x2F) else Color.rgb(0xCB, 0xCE, 0xD6)
    private val pressedColor = if (night) Color.rgb(0x5A, 0x5C, 0x63) else Color.rgb(0xB4, 0xB8, 0xC2)

    init {
        orientation = VERTICAL
        setBackgroundColor(if (night) Color.rgb(0x1B, 0x1B, 0x1F) else Color.rgb(0xE6, 0xE8, 0xED))
        val pad = dp(3)
        setPadding(pad, pad, pad, pad)
        // Stay above the navigation bar, which overlaps the window on Android 15+.
        setOnApplyWindowInsetsListener { _, insets ->
            val bottom = if (Build.VERSION.SDK_INT >= 30) {
                insets.getInsets(WindowInsets.Type.systemBars()).bottom
            } else {
                @Suppress("DEPRECATION") insets.systemWindowInsetBottom
            }
            setPadding(pad, pad, pad, pad + bottom)
            insets
        }
    }

    /** [engine] is null in fields that take plain characters; key caps then show those. */
    fun show(engine: TypewriterEngine?, showGlobe: Boolean) {
        this.engine = engine
        this.showGlobe = showGlobe
        layer = "main"
        shift = Shift.OFF
        rebuild()
    }

    private fun rebuild() {
        removeAllViews()
        val rows = rows() ?: return
        for (i in 0 until rows.length()) {
            val row = LinearLayout(context)
            val keys = rows.getJSONArray(i)
            for (k in 0 until keys.length()) {
                val key = keys.getString(k)
                if (key == "{globe}" && !showGlobe) continue
                row.addView(keyView(key), LayoutParams(0, LayoutParams.MATCH_PARENT, weight(key)))
            }
            addView(row, LayoutParams(LayoutParams.MATCH_PARENT, dp(52)))
        }
    }

    private fun rows(): JSONArray? =
        layers?.optJSONObject(layer)?.optJSONArray(if (shift == Shift.OFF) "plain" else "shift")

    private fun weight(key: String) = when (key) {
        "{space}" -> 4f
        "{shift}", "{backspace}", "{enter}", "{symbols}", "{main}" -> 1.5f
        else -> 1f
    }

    private fun keyView(key: String): View {
        val special = key.length > 1
        return TextView(context).apply {
            gravity = Gravity.CENTER
            setTextColor(textColor)
            maxLines = 1
            setTextSize(TypedValue.COMPLEX_UNIT_DIP, if (special) 18f else 21f)
            background = keyBackground(if (special && key != "{space}") specialColor else keyColor)
            text = caption(key)
            contentDescription = description(key)
            isClickable = true
            setOnClickListener { press(key) }
            when (key) {
                "{backspace}" -> repeatWhileHeld(this)
                "{shift}" -> setOnLongClickListener { shift = Shift.LOCKED; rebuild(); true }
                "{globe}" -> setOnLongClickListener { listener.onKeyboardPicker(); true }
            }
        }
    }

    private fun caption(key: String): String = when (key) {
        "{shift}" -> if (shift == Shift.LOCKED) "⇪" else "⇧"
        "{backspace}" -> "⌫"
        "{globe}" -> "🌐"
        "{enter}" -> "⏎"
        "{space}" -> if (engine == null) "English" else "தமிழ்"
        "{symbols}" -> "123"
        "{main}" -> if (engine == null) "ABC" else "அஆ"
        else -> engine?.legend(key[0]) ?: key
    }

    private fun description(key: String): CharSequence? = when (key) {
        "{shift}" -> R.string.key_shift
        "{backspace}" -> R.string.key_backspace
        "{globe}" -> R.string.key_globe
        "{enter}" -> R.string.key_enter
        "{space}" -> R.string.key_space
        "{symbols}" -> R.string.key_symbols
        "{main}" -> R.string.key_main
        else -> null
    }?.let(context::getString)

    private fun press(key: String) {
        performHapticFeedback(HapticFeedbackConstants.KEYBOARD_TAP)
        when (key) {
            "{shift}" -> setShift(if (shift == Shift.OFF) Shift.ONCE else Shift.OFF)
            "{symbols}" -> setLayer("symbols")
            "{main}" -> setLayer("main")
            "{backspace}" -> listener.onBackspace()
            "{enter}" -> listener.onEnter()
            "{globe}" -> listener.onNextKeyboard()
            "{space}" -> listener.onCharacter(' ')
            else -> {
                listener.onCharacter(key[0])
                if (shift == Shift.ONCE) setShift(Shift.OFF)
            }
        }
    }

    private fun setShift(value: Shift) {
        shift = value
        rebuild()
    }

    private fun setLayer(value: String) {
        layer = value
        setShift(Shift.OFF)
    }

    private fun repeatWhileHeld(view: View) {
        var repeated = false
        val again = object : Runnable {
            override fun run() {
                repeated = true
                listener.onBackspace()
                view.postDelayed(this, 50)
            }
        }
        view.setOnTouchListener { _, event ->
            when (event.actionMasked) {
                MotionEvent.ACTION_DOWN -> {
                    repeated = false
                    view.postDelayed(again, 400)
                }
                MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> view.removeCallbacks(again)
            }
            // A short tap goes on to become a click; the end of a long hold must not.
            val ended = repeated && event.actionMasked == MotionEvent.ACTION_UP
            if (ended) view.isPressed = false
            ended
        }
    }

    private fun keyBackground(color: Int) = StateListDrawable().apply {
        fun shape(fill: Int) = GradientDrawable().apply {
            setColor(fill)
            cornerRadius = dp(6).toFloat()
            setStroke(dp(3), Color.TRANSPARENT) // gap between keys
        }
        addState(intArrayOf(android.R.attr.state_pressed), shape(pressedColor))
        addState(intArrayOf(), shape(color))
    }

    private fun dp(value: Int) = (value * resources.displayMetrics.density).toInt()
}
