package com.kalas.tamiltypewriter

/**
 * The shared Rust engine. Use from one thread only, and [close] it when done.
 *
 * @throws IllegalArgumentException if [layoutJson] is not a valid layout
 */
class TypewriterEngine(layoutJson: String) : AutoCloseable {

    /** Insert [commit], then show [preedit] as composing text, then pass the key on if not [consumed]. */
    data class Output(val commit: String, val preedit: String, val consumed: Boolean)

    private var handle = nativeNew(layoutJson)
    private val buffer = arrayOfNulls<String>(2)

    val isComposing: Boolean get() = nativeIsComposing(handle)

    fun process(ch: Char): Output = output(nativeProcess(handle, ch.code, buffer))
    fun backspace(): Output = output(nativeBackspace(handle, buffer))
    fun flush(): Output = output(nativeFlush(handle, buffer))
    fun reset() = nativeReset(handle)

    /** Text before the cursor: null if the app cannot say, empty at the start. */
    fun setContext(before: CharSequence?) =
        nativeSetContext(handle, if (before == null) -1 else before.lastOrNull()?.code ?: 0)

    /** US QWERTY character for an evdev scan code, or null for other keys. */
    fun physicalChar(scanCode: Int, shift: Boolean, caps: Boolean): Char? =
        nativePhysicalChar(handle, scanCode, shift, caps).takeIf { it != 0 }?.toChar()

    /** Key cap text, or null if the layout leaves the key alone. */
    fun legend(ch: Char): String? = nativeLegend(handle, ch.code)

    override fun close() {
        nativeFree(handle)
        handle = 0
    }

    private fun output(consumed: Boolean) = Output(buffer[0].orEmpty(), buffer[1].orEmpty(), consumed)

    private companion object {
        init {
            System.loadLibrary("kalas_tamil_jni")
        }

        @JvmStatic external fun nativeNew(json: String): Long
        @JvmStatic external fun nativeFree(handle: Long)
        @JvmStatic external fun nativeProcess(handle: Long, ch: Int, out: Array<String?>): Boolean
        @JvmStatic external fun nativeBackspace(handle: Long, out: Array<String?>): Boolean
        @JvmStatic external fun nativeFlush(handle: Long, out: Array<String?>): Boolean
        @JvmStatic external fun nativeReset(handle: Long)
        @JvmStatic external fun nativeIsComposing(handle: Long): Boolean
        @JvmStatic external fun nativeSetContext(handle: Long, codePoint: Int)
        @JvmStatic external fun nativePhysicalChar(handle: Long, scan: Int, shift: Boolean, caps: Boolean): Int
        @JvmStatic external fun nativeLegend(handle: Long, ch: Int): String?
    }
}
