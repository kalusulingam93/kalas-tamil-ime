//! JNI bridge matching `com.kalas.tamiltypewriter.TypewriterEngine`.

use jni::objects::{JClass, JObjectArray, JString};
use jni::sys::{jboolean, jint, jlong, jstring};
use jni::JNIEnv;
use kalas_tamil_engine::{Context, Engine, Layout, Output};
use std::panic::{catch_unwind, AssertUnwindSafe};
use std::sync::Arc;

/// # Safety
/// `handle` is 0 or a pointer returned by `nativeNew` that is still alive. The
/// Kotlin class guarantees this and is confined to the main thread.
unsafe fn engine<'a>(handle: jlong) -> Option<&'a mut Engine> {
    (handle as *mut Engine).as_mut()
}

fn guard<T>(fallback: T, f: impl FnOnce() -> T) -> T {
    catch_unwind(AssertUnwindSafe(f)).unwrap_or(fallback)
}

fn put(env: &mut JNIEnv, array: &JObjectArray, out: Output) -> jboolean {
    for (i, text) in [&out.commit, &out.preedit].into_iter().enumerate() {
        let Ok(s) = env.new_string(text) else { return 0 };
        if env.set_object_array_element(array, i as i32, s).is_err() {
            return 0;
        }
    }
    out.consumed.into()
}

#[no_mangle]
pub extern "system" fn Java_com_kalas_tamiltypewriter_TypewriterEngine_nativeNew(mut env: JNIEnv, _: JClass, json: JString) -> jlong {
    let Ok(text) = env.get_string(&json).map(String::from) else { return 0 };
    match guard(Err("internal error".to_string()), || Layout::from_json(&text).map_err(|e| e.to_string())) {
        Ok(layout) => Box::into_raw(Box::new(Engine::new(Arc::new(layout)))) as jlong,
        Err(message) => {
            let _ = env.throw_new("java/lang/IllegalArgumentException", message);
            0
        }
    }
}

#[no_mangle]
pub extern "system" fn Java_com_kalas_tamiltypewriter_TypewriterEngine_nativeFree(_: JNIEnv, _: JClass, handle: jlong) {
    if handle != 0 {
        drop(unsafe { Box::from_raw(handle as *mut Engine) });
    }
}

#[no_mangle]
pub extern "system" fn Java_com_kalas_tamiltypewriter_TypewriterEngine_nativeProcess(mut env: JNIEnv, _: JClass, handle: jlong, ch: jint, out: JObjectArray) -> jboolean {
    let result = guard(Output::default(), || match (unsafe { engine(handle) }, u32::try_from(ch).ok().and_then(char::from_u32)) {
        (Some(e), Some(c)) => e.process(c),
        (Some(e), None) => e.flush(),
        _ => Output::default(),
    });
    put(&mut env, &out, result)
}

#[no_mangle]
pub extern "system" fn Java_com_kalas_tamiltypewriter_TypewriterEngine_nativeBackspace(mut env: JNIEnv, _: JClass, handle: jlong, out: JObjectArray) -> jboolean {
    let result = guard(Output::default(), || unsafe { engine(handle) }.map(Engine::backspace).unwrap_or_default());
    put(&mut env, &out, result)
}

#[no_mangle]
pub extern "system" fn Java_com_kalas_tamiltypewriter_TypewriterEngine_nativeFlush(mut env: JNIEnv, _: JClass, handle: jlong, out: JObjectArray) -> jboolean {
    let result = guard(Output::default(), || unsafe { engine(handle) }.map(Engine::flush).unwrap_or_default());
    put(&mut env, &out, result)
}

#[no_mangle]
pub extern "system" fn Java_com_kalas_tamiltypewriter_TypewriterEngine_nativeReset(_: JNIEnv, _: JClass, handle: jlong) {
    guard((), || {
        if let Some(e) = unsafe { engine(handle) } {
            e.reset();
        }
    });
}

#[no_mangle]
pub extern "system" fn Java_com_kalas_tamiltypewriter_TypewriterEngine_nativeIsComposing(_: JNIEnv, _: JClass, handle: jlong) -> jboolean {
    unsafe { engine(handle) }.is_some_and(|e| e.is_composing()).into()
}

/// `code_point`: -1 unknown, 0 start of text, otherwise the character.
#[no_mangle]
pub extern "system" fn Java_com_kalas_tamiltypewriter_TypewriterEngine_nativeSetContext(_: JNIEnv, _: JClass, handle: jlong, code_point: jint) {
    if let Some(e) = unsafe { engine(handle) } {
        e.set_context(match code_point {
            0 => Context::Start,
            n => u32::try_from(n).ok().and_then(char::from_u32).map_or(Context::Unknown, Context::Char),
        });
    }
}

#[no_mangle]
pub extern "system" fn Java_com_kalas_tamiltypewriter_TypewriterEngine_nativePhysicalChar(_: JNIEnv, _: JClass, handle: jlong, scan: jint, shift: jboolean, caps: jboolean) -> jint {
    unsafe { engine(handle) }
        .and_then(|e| e.layout().physical_char(scan as u32, shift != 0, caps != 0))
        .map_or(0, |c| c as jint)
}

#[no_mangle]
pub extern "system" fn Java_com_kalas_tamiltypewriter_TypewriterEngine_nativeLegend(env: JNIEnv, _: JClass, handle: jlong, ch: jint) -> jstring {
    let text = unsafe { engine(handle) }.and_then(|e| e.layout().legend(char::from_u32(ch as u32)?));
    text.and_then(|t| env.new_string(t).ok()).map_or(std::ptr::null_mut(), |s| s.into_raw())
}
