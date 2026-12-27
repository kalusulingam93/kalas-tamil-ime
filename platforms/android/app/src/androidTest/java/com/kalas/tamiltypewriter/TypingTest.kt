package com.kalas.tamiltypewriter

import android.content.Intent
import android.view.KeyEvent
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.uiautomator.By
import androidx.test.uiautomator.BySelector
import androidx.test.uiautomator.UiDevice
import androidx.test.uiautomator.UiObject2
import androidx.test.uiautomator.Until
import java.io.File
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.fail
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith

/** Types on the real keyboard into a real text field. */
@RunWith(AndroidJUnit4::class)
class TypingTest {
    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private val context = instrumentation.targetContext
    private val device = UiDevice.getInstance(instrumentation)
    private val json = context.assets.open("tamil-old-typewriter.json").bufferedReader().use { it.readText() }
    private val engine = TypewriterEngine(json)

    @Before
    fun openField() {
        val ime = "${context.packageName}/.KalasTamilIme"
        device.executeShellCommand("settings put secure show_ime_with_hard_keyboard 1")
        device.executeShellCommand("ime enable $ime")
        device.executeShellCommand("ime set $ime")
        context.startActivity(
            Intent(context, SetupActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK),
        )
        // The very first focus can come before the system has bound the keyboard.
        for (attempt in 1..5) {
            find(FIELD).click()
            if (device.wait(Until.hasObject(key('f')), 4_000)) return
        }
        screenshot()
        fail("the keyboard did not appear")
    }

    private fun screenshot() = device.takeScreenshot(File(context.getExternalFilesDir(null), "keyboard.png"))

    /** By class too: the text field may hold the same letter as the key. */
    private fun key(ch: Char): BySelector = By.clazz("android.widget.TextView").text(engine.legend(ch)!!)

    private fun find(selector: BySelector): UiObject2 {
        val found = device.wait(Until.findObject(selector), 10_000)
        if (found == null) screenshot()
        assertNotNull("not on screen: $selector", found)
        return found
    }

    private fun text() = find(FIELD).text.orEmpty()

    private fun keysOf(shift: String): List<String> {
        val rows = JSONObject(json).getJSONObject("touch").getJSONObject("main").getJSONArray(shift)
        return (0 until rows.length()).flatMap { r -> rows.getJSONArray(r).let { row -> (0 until row.length()).map(row::getString) } }
    }

    private fun touch(keys: String) = keys.forEach { ch ->
        when (ch) {
            ' ' -> find(By.desc(context.getString(R.string.key_space))).click()
            '\b' -> find(By.desc(context.getString(R.string.key_backspace))).click()
            else -> {
                if ("$ch" !in keysOf("plain")) {
                    check("$ch" in keysOf("shift")) { "$ch is not on the main layer" }
                    find(By.desc(context.getString(R.string.key_shift))).click()
                }
                find(key(ch)).click()
            }
        }
        device.waitForIdle()
    }

    private fun hardware(keys: String) {
        keys.forEach { ch ->
            when (ch) {
                ' ' -> device.pressKeyCode(KeyEvent.KEYCODE_SPACE)
                '\b' -> device.pressKeyCode(KeyEvent.KEYCODE_DEL)
                ';' -> device.pressKeyCode(KeyEvent.KEYCODE_SEMICOLON)
                in '0'..'9' -> device.pressKeyCode(KeyEvent.KEYCODE_0 + (ch - '0'))
                in 'A'..'Z' -> device.pressKeyCode(KeyEvent.KEYCODE_A + (ch - 'A'), KeyEvent.META_SHIFT_ON)
                else -> device.pressKeyCode(KeyEvent.KEYCODE_A + (ch - 'a'))
            }
        }
        Thread.sleep(300)
    }

    @Test
    fun touchKeyboard() {
        touch("jpk;H ")
        screenshot()
        assertEquals("தமிழ் ", text())
        touch("bkh;jj;k ")
        assertEquals("தமிழ் மொத்தம் ", text())
    }

    @Test
    fun touchBackspace() {
        touch("f;\bf")
        assertEquals("கக", text())
        touch("\b\b")
        assertEquals("", text().takeUnless { it == context.getString(R.string.setup_try) }.orEmpty())
    }

    @Test
    fun pendingSignDisappearsWithTheKeyboard() {
        touch("fb")
        device.pressBack()
        device.waitForIdle()
        find(FIELD).click()
        touch("m")
        assertEquals("கஅ", text().replace("\u00A0", ""))
    }

    @Test
    fun hardwareKeyboard() {
        hardware("jpk;H A500 bfh\b\b\bm ")
        assertEquals("தமிழ் ₹500 அ ", text())
    }

    private companion object {
        val FIELD: BySelector = By.clazz("android.widget.EditText")
    }
}
