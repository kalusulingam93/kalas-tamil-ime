package com.kalas.tamiltypewriter

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test

/** Checks the JNI bridge; typing behaviour is covered by the Rust tests. */
class TypewriterEngineTest {
    private val json = File(System.getProperty("kalas.layout")!!).readText()

    @Test
    fun typesThroughTheBridge() = TypewriterEngine(json).use { engine ->
        engine.setContext("")
        "bfh".forEach { assertTrue(engine.process(it).consumed) }
        assertTrue(engine.isComposing)
        assertEquals(TypewriterEngine.Output("", "கெ", true), engine.backspace())
        assertEquals(TypewriterEngine.Output("கெ", "", false), engine.process(' '))
        assertFalse(engine.backspace().consumed)
    }

    @Test
    fun usesTheTextBeforeTheCursor() = TypewriterEngine(json).use { engine ->
        engine.setContext("க")
        assertEquals("ா", engine.process('h').commit)
        engine.setContext("")
        assertEquals("ர", engine.process('h').preedit)
    }

    @Test
    fun keysAndLegends() = TypewriterEngine(json).use { engine ->
        assertEquals('F', engine.physicalChar(33, shift = true, caps = false))
        assertNull(engine.physicalChar(55, shift = false, caps = false))
        assertEquals("கு", engine.legend('F'))
        assertNull(engine.legend('1'))
    }

    @Test
    fun rejectsABadLayout() {
        assertThrows(IllegalArgumentException::class.java) { TypewriterEngine("{}") }
    }
}
