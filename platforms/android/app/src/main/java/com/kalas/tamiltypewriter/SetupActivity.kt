package com.kalas.tamiltypewriter

import android.app.Activity
import android.content.Intent
import android.os.Bundle
import android.provider.Settings
import android.view.inputmethod.InputMethodManager
import android.widget.Button
import android.widget.EditText
import android.widget.LinearLayout
import android.widget.TextView

/** The two steps Android requires from the user before a keyboard can be used. */
class SetupActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val pad = (20 * resources.displayMetrics.density).toInt()
        // fitsSystemWindows replaces a view's own padding, hence two layouts.
        val outer = LinearLayout(this).apply { fitsSystemWindows = true }
        setContentView(outer)
        outer.addView(LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(pad, pad, pad, pad)
            addView(Button(context).apply {
                setText(R.string.setup_enable)
                setOnClickListener { startActivity(Intent(Settings.ACTION_INPUT_METHOD_SETTINGS)) }
            })
            addView(Button(context).apply {
                setText(R.string.setup_choose)
                setOnClickListener { getSystemService(InputMethodManager::class.java)?.showInputMethodPicker() }
            })
            addView(EditText(context).apply { setHint(R.string.setup_try) })
            addView(TextView(context).apply { setText(R.string.setup_note) })
        }, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT))
    }
}
