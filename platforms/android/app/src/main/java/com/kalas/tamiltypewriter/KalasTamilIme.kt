package com.kalas.tamiltypewriter

import android.inputmethodservice.InputMethodService
import android.text.InputType
import android.util.Log
import android.view.KeyEvent
import android.view.View
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputMethodManager

/** Tamil Old Typewriter for both the touch keyboard and hardware keyboards. */
class KalasTamilIme : InputMethodService(), KeyboardView.Listener {

    private var layoutJson = ""
    /** Null if the layout could not be loaded; keys then behave as plain English. */
    private var engine: TypewriterEngine? = null
    private var keyboard: KeyboardView? = null

    /** Composing text currently shown in the app. */
    private var shown = ""
    /** Password and numeric fields take plain characters. */
    private var rawField = false
    /** Hardware keys whose release must be swallowed too. */
    private val consumedKeys = HashSet<Int>()

    private val active: TypewriterEngine? get() = engine.takeUnless { rawField }

    override fun onCreate() {
        super.onCreate()
        try {
            layoutJson = assets.open(LAYOUT_FILE).bufferedReader().use { it.readText() }
            engine = TypewriterEngine(layoutJson)
        } catch (e: Exception) {
            Log.e(TAG, "Layout not loaded; typing plain characters", e)
        }
    }

    override fun onDestroy() {
        engine?.close()
        engine = null
        super.onDestroy()
    }

    // ---- input session ----------------------------------------------------

    override fun onStartInput(attribute: EditorInfo?, restarting: Boolean) {
        super.onStartInput(attribute, restarting)
        forget()
        rawField = attribute != null && isRaw(attribute.inputType)
    }

    override fun onStartInputView(info: EditorInfo?, restarting: Boolean) {
        super.onStartInputView(info, restarting)
        keyboard?.show(engine.takeUnless { rawField }, shouldOfferSwitchingToNextInputMethod())
    }

    override fun onFinishInput() {
        endCompositionInPlace(null)
        super.onFinishInput()
    }

    override fun onUpdateSelection(
        oldSelStart: Int, oldSelEnd: Int, newSelStart: Int, newSelEnd: Int,
        candidatesStart: Int, candidatesEnd: Int,
    ) {
        super.onUpdateSelection(oldSelStart, oldSelEnd, newSelStart, newSelEnd, candidatesStart, candidatesEnd)
        // The user tapped elsewhere while a syllable was open.
        val composing = candidatesStart in 0 until candidatesEnd
        if (shown.isNotEmpty() && composing && (newSelStart != candidatesEnd || newSelEnd != candidatesEnd)) {
            val length = candidatesEnd - candidatesStart
            fun afterErasing(at: Int) = if (at >= candidatesEnd) at - length else at.coerceAtMost(candidatesStart)
            endCompositionInPlace(afterErasing(newSelStart) to afterErasing(newSelEnd))
        }
    }

    private fun isRaw(inputType: Int): Boolean {
        val variation = inputType and InputType.TYPE_MASK_VARIATION
        return when (inputType and InputType.TYPE_MASK_CLASS) {
            InputType.TYPE_CLASS_NUMBER, InputType.TYPE_CLASS_PHONE, InputType.TYPE_CLASS_DATETIME -> true
            InputType.TYPE_CLASS_TEXT ->
                variation == InputType.TYPE_TEXT_VARIATION_PASSWORD ||
                    variation == InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD ||
                    variation == InputType.TYPE_TEXT_VARIATION_WEB_PASSWORD
            else -> false
        }
    }

    // ---- hardware keyboard ------------------------------------------------

    override fun onKeyDown(keyCode: Int, event: KeyEvent): Boolean {
        val engine = active
        if (engine == null || currentInputConnection == null || isModifier(keyCode)) return super.onKeyDown(keyCode, event)

        val handled = when {
            event.isCtrlPressed || event.isAltPressed || event.isMetaPressed -> false
            keyCode == KeyEvent.KEYCODE_DEL && !event.isShiftPressed -> backspace(engine)
            else -> hardwareChar(engine, keyCode, event)?.let { type(engine, it) } ?: false
        }
        if (handled) {
            consumedKeys.add(keyCode)
            return true
        }
        // Enter, Tab, arrows, shortcuts: finish our text, then let the app act.
        flush(engine)
        return super.onKeyDown(keyCode, event)
    }

    override fun onKeyUp(keyCode: Int, event: KeyEvent): Boolean =
        consumedKeys.remove(keyCode) || super.onKeyUp(keyCode, event)

    private fun hardwareChar(engine: TypewriterEngine, keyCode: Int, event: KeyEvent): Char? {
        if (keyCode in KeyEvent.KEYCODE_NUMPAD_0..KeyEvent.KEYCODE_NUMPAD_RIGHT_PAREN) return null
        // Position on the keyboard, so the Latin layout chosen in Settings is irrelevant.
        if (event.scanCode != 0) return engine.physicalChar(event.scanCode, event.isShiftPressed, event.isCapsLockOn)
        // Remote desktops and emulators send no scan code.
        return event.unicodeChar.takeIf { it in 0x21..0x7E }?.toChar()
    }

    private fun isModifier(keyCode: Int) =
        KeyEvent.isModifierKey(keyCode) || keyCode == KeyEvent.KEYCODE_CAPS_LOCK || keyCode == KeyEvent.KEYCODE_NUM_LOCK

    // ---- touch keyboard ---------------------------------------------------

    override fun onCreateInputView(): View =
        KeyboardView(this, layoutJson, this).also {
            keyboard = it
            it.show(active, shouldOfferSwitchingToNextInputMethod())
        }

    /** Full screen extraction would hide the cell or line being edited. */
    override fun onEvaluateFullscreenMode() = false

    override fun onCharacter(ch: Char) {
        val engine = active
        if (engine == null || !type(engine, ch)) currentInputConnection?.commitText(ch.toString(), 1)
    }

    override fun onBackspace() {
        val engine = active
        if (engine == null || !backspace(engine)) sendDownUpKeyEvents(KeyEvent.KEYCODE_DEL)
    }

    override fun onEnter() {
        active?.let(::flush)
        if (!sendDefaultEditorAction(true)) sendKeyChar('\n')
    }

    override fun onNextKeyboard() {
        active?.let(::flush)
        switchToNextInputMethod(false)
    }

    override fun onKeyboardPicker() {
        active?.let(::flush)
        getSystemService(InputMethodManager::class.java)?.showInputMethodPicker()
    }

    // ---- engine to app ----------------------------------------------------

    /** Returns whether the engine used the key. If not, the syllable is already finished. */
    private fun type(engine: TypewriterEngine, ch: Char): Boolean {
        if (!engine.isComposing) engine.setContext(currentInputConnection?.getTextBeforeCursor(1, 0))
        val out = engine.process(ch)
        apply(out)
        return out.consumed
    }

    private fun backspace(engine: TypewriterEngine): Boolean {
        val out = engine.backspace()
        if (out.consumed) apply(out)
        return out.consumed
    }

    private fun flush(engine: TypewriterEngine) = apply(engine.flush())

    private fun apply(out: TypewriterEngine.Output) {
        val ic = currentInputConnection ?: return forget()
        ic.beginBatchEdit()
        // commitText replaces the composing text, including with nothing.
        if (out.commit.isNotEmpty() || (shown.isNotEmpty() && out.preedit.isEmpty())) ic.commitText(out.commit, 1)
        if (out.preedit.isNotEmpty()) ic.setComposingText(out.preedit, 1)
        ic.endBatchEdit()
        shown = out.preedit
    }

    /**
     * The cursor or the focus is already elsewhere: leave a finished syllable
     * where it is, erase a prefix sign that never got its consonant.
     */
    private fun endCompositionInPlace(selectionAfterErasing: Pair<Int, Int>?) {
        val orphan = shown.isNotEmpty() && engine?.flush()?.commit.isNullOrEmpty()
        currentInputConnection?.takeIf { shown.isNotEmpty() }?.run {
            beginBatchEdit()
            if (orphan) setComposingText("", 1)
            finishComposingText()
            if (orphan && selectionAfterErasing != null) setSelection(selectionAfterErasing.first, selectionAfterErasing.second)
            endBatchEdit()
        }
        forget()
    }

    private fun forget() {
        engine?.reset()
        shown = ""
        consumedKeys.clear()
    }

    private companion object {
        const val TAG = "KalasTamilIme"
        const val LAYOUT_FILE = "tamil-old-typewriter.json"
    }
}
