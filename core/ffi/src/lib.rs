//! C ABI over the engine. See `include/kalas_tamil_core.h` for the contract.
//!
//! This code runs inside other people's processes, so nothing may unwind or
//! abort across the boundary: every entry point catches panics and falls back
//! to "key not handled".

use kalas_tamil_engine::{Context, Engine, Layout, Output};
use std::ffi::c_char;
use std::panic::{catch_unwind, AssertUnwindSafe};
use std::sync::Arc;

pub const COMMIT_CAP: usize = 64;
pub const PREEDIT_CAP: usize = 32;

pub struct KteEngine(Engine);

#[repr(C)]
pub struct KteOutput {
    pub commit: [u16; COMMIT_CAP],
    pub preedit: [u16; PREEDIT_CAP],
    pub commit_len: u32,
    pub preedit_len: u32,
    pub consumed: u32,
}

impl KteOutput {
    pub const EMPTY: Self = Self {
        commit: [0; COMMIT_CAP],
        preedit: [0; PREEDIT_CAP],
        commit_len: 0,
        preedit_len: 0,
        consumed: 0,
    };
}

fn guard<T>(fallback: T, f: impl FnOnce() -> T) -> T {
    catch_unwind(AssertUnwindSafe(f)).unwrap_or(fallback)
}

fn copy_utf16(text: &str, buffer: &mut [u16]) -> usize {
    let mut n = 0;
    for ch in text.chars() {
        let len = ch.len_utf16();
        if n + len > buffer.len() {
            break;
        }
        ch.encode_utf16(&mut buffer[n..]);
        n += len;
    }
    n
}

unsafe fn run(engine: *mut KteEngine, out: *mut KteOutput, f: impl FnOnce(&mut Engine) -> Output) {
    let Some(out) = out.as_mut() else { return };
    *out = KteOutput::EMPTY;
    let Some(engine) = engine.as_mut() else { return };
    let result = guard(Output::default(), || f(&mut engine.0));
    out.commit_len = copy_utf16(&result.commit, &mut out.commit) as u32;
    out.preedit_len = copy_utf16(&result.preedit, &mut out.preedit) as u32;
    out.consumed = result.consumed.into();
}

/// # Safety
/// `json` must point to `json_len` readable bytes and `error`, if not null, to
/// `error_cap` writable bytes.
#[no_mangle]
pub unsafe extern "C" fn kte_engine_new(json: *const u8, json_len: usize, error: *mut c_char, error_cap: usize) -> *mut KteEngine {
    let result = if json.is_null() {
        Err("layout is empty".to_string())
    } else {
        let bytes = std::slice::from_raw_parts(json, json_len);
        guard(Err("internal error".to_string()), || {
            let text = std::str::from_utf8(bytes).map_err(|_| "layout is not UTF-8".to_string())?;
            Layout::from_json(text).map_err(|e| e.to_string())
        })
    };
    let message = match result {
        Ok(layout) => return Box::into_raw(Box::new(KteEngine(Engine::new(Arc::new(layout))))),
        Err(m) => m,
    };
    if !error.is_null() && error_cap > 0 {
        let mut n = message.len().min(error_cap - 1);
        while !message.is_char_boundary(n) {
            n -= 1;
        }
        std::ptr::copy_nonoverlapping(message.as_ptr(), error.cast::<u8>(), n);
        *error.add(n) = 0;
    }
    std::ptr::null_mut()
}

/// # Safety
/// `engine` must come from [`kte_engine_new`] and not be used afterwards.
#[no_mangle]
pub unsafe extern "C" fn kte_engine_free(engine: *mut KteEngine) {
    if !engine.is_null() {
        drop(Box::from_raw(engine));
    }
}

/// # Safety
/// `engine` and `out` must be null or valid.
#[no_mangle]
pub unsafe extern "C" fn kte_process(engine: *mut KteEngine, ch: u32, out: *mut KteOutput) {
    run(engine, out, |e| match char::from_u32(ch) {
        Some(c) => e.process(c),
        None => e.flush(),
    });
}

/// # Safety
/// `engine` and `out` must be null or valid.
#[no_mangle]
pub unsafe extern "C" fn kte_backspace(engine: *mut KteEngine, out: *mut KteOutput) {
    run(engine, out, Engine::backspace);
}

/// # Safety
/// `engine` and `out` must be null or valid.
#[no_mangle]
pub unsafe extern "C" fn kte_flush(engine: *mut KteEngine, out: *mut KteOutput) {
    run(engine, out, Engine::flush);
}

/// # Safety
/// `engine` must be null or valid.
#[no_mangle]
pub unsafe extern "C" fn kte_reset(engine: *mut KteEngine) {
    if let Some(e) = engine.as_mut() {
        guard((), || e.0.reset());
    }
}

/// # Safety
/// `engine` must be null or valid.
#[no_mangle]
pub unsafe extern "C" fn kte_set_context(engine: *mut KteEngine, code_point: i32) {
    if let Some(e) = engine.as_mut() {
        let context = match code_point {
            0 => Context::Start,
            n => u32::try_from(n).ok().and_then(char::from_u32).map_or(Context::Unknown, Context::Char),
        };
        guard((), || e.0.set_context(context));
    }
}

unsafe fn ask<T>(engine: *const KteEngine, none: T, f: impl FnOnce(&Engine) -> T) -> T
where
    T: Copy,
{
    match engine.as_ref() {
        Some(e) => guard(none, || f(&e.0)),
        None => none,
    }
}

/// # Safety
/// `engine` must be null or valid.
#[no_mangle]
pub unsafe extern "C" fn kte_would_consume(engine: *const KteEngine, ch: u32) -> u32 {
    ask(engine, 0, |e| char::from_u32(ch).is_some_and(|c| e.would_consume(c)).into())
}

/// # Safety
/// `engine` must be null or valid.
#[no_mangle]
pub unsafe extern "C" fn kte_is_composing(engine: *const KteEngine) -> u32 {
    ask(engine, 0, |e| e.is_composing().into())
}

/// # Safety
/// `engine` must be null or valid.
#[no_mangle]
pub unsafe extern "C" fn kte_is_pending(engine: *const KteEngine) -> u32 {
    ask(engine, 0, |e| e.is_pending().into())
}

/// # Safety
/// `engine` must be null or valid.
#[no_mangle]
pub unsafe extern "C" fn kte_physical_char(engine: *const KteEngine, scan: u32, shift: u32, caps: u32) -> u32 {
    ask(engine, 0, |e| e.layout().physical_char(scan, shift != 0, caps != 0).map_or(0, u32::from))
}

/// # Safety
/// `engine` must be null or valid; `buffer` must hold `cap` UTF-16 units.
#[no_mangle]
pub unsafe extern "C" fn kte_legend(engine: *const KteEngine, ch: u32, buffer: *mut u16, cap: usize) -> usize {
    let (Some(e), Some(c)) = (engine.as_ref(), char::from_u32(ch)) else { return 0 };
    if buffer.is_null() {
        return 0;
    }
    let Some(text) = guard(None, || e.0.layout().legend(c)) else { return 0 };
    copy_utf16(&text, std::slice::from_raw_parts_mut(buffer, cap))
}

#[cfg(test)]
mod tests {
    use super::*;

    const JSON: &[u8] = include_bytes!("../../../layout/tamil-old-typewriter.json");

    fn text(units: &[u16], len: u32) -> String {
        String::from_utf16(&units[..len as usize]).unwrap()
    }

    #[test]
    fn round_trip_through_c_abi() {
        unsafe {
            let e = kte_engine_new(JSON.as_ptr(), JSON.len(), std::ptr::null_mut(), 0);
            assert!(!e.is_null());
            let mut out = KteOutput::EMPTY;
            for c in "bfh".chars() {
                kte_process(e, c as u32, &mut out);
            }
            assert_eq!(text(&out.preedit, out.preedit_len), "கொ");
            assert_eq!(kte_is_composing(e), 1);
            kte_flush(e, &mut out);
            assert_eq!(text(&out.commit, out.commit_len), "கொ");
            assert_eq!(kte_is_composing(e), 0);
            assert_eq!(kte_physical_char(e, 0x21, 1, 0), 'F' as u32);
            assert_eq!(kte_physical_char(e, 0x4F, 0, 0), 0, "numpad is never mapped");
            kte_engine_free(e);
        }
    }

    #[test]
    fn bad_layout_reports_an_error() {
        let mut err = [0 as c_char; 16];
        unsafe {
            assert!(kte_engine_new(b"{".as_ptr(), 1, err.as_mut_ptr(), err.len()).is_null());
            assert_eq!(err[15], 0);
            assert_ne!(err[0], 0);
        }
    }

    #[test]
    fn null_engine_is_harmless() {
        let mut out = KteOutput::EMPTY;
        unsafe {
            kte_process(std::ptr::null_mut(), 'f' as u32, &mut out);
            kte_engine_free(std::ptr::null_mut());
        }
        assert_eq!(out.consumed, 0);
    }
}
