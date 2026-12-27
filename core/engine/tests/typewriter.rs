//! Engine behaviour, on a fixed Bamini layout so that changing the shipped
//! layout never touches these. See shipped_layout.rs for that one.
//!
//! `Doc` plays the part of an application text field, so the
//! assertions are about the text a user would end up with.

use kalas_tamil_engine::{Context, Engine, Layout};
use std::sync::Arc;
use unicode_normalization::is_nfc;

const JSON: &str = include_str!("bamini-fixture.json");

fn layout() -> Arc<Layout> {
    Arc::new(Layout::from_json(JSON).unwrap())
}

struct Doc {
    engine: Engine,
    text: String,
    preedit: String,
    /// Whether this app lets the IME read text before the cursor.
    readable: bool,
}

impl Doc {
    fn new() -> Self {
        Self::with(layout())
    }
    fn with(layout: Arc<Layout>) -> Self {
        Self { engine: Engine::new(layout), text: String::new(), preedit: String::new(), readable: true }
    }
    fn containing(text: &str) -> Self {
        Self { text: text.into(), ..Self::new() }
    }
    fn context(&mut self) {
        self.engine.set_context(match (self.readable, self.text.chars().last()) {
            (false, _) => Context::Unknown,
            (true, None) => Context::Start,
            (true, Some(c)) => Context::Char(c),
        });
    }
    fn key(&mut self, ch: char) -> &mut Self {
        self.context();
        let predicted = self.engine.would_consume(ch);
        let out = self.engine.process(ch);
        assert_eq!(predicted, out.consumed, "would_consume disagrees for {ch:?}");
        self.text += &out.commit;
        self.preedit = out.preedit;
        if !out.consumed {
            assert!(self.preedit.is_empty(), "key passed through during composition");
            self.text.push(ch);
        }
        self
    }
    fn keys(&mut self, keys: &str) -> &mut Self {
        for c in keys.chars() {
            self.key(c);
        }
        self
    }
    fn backspace(&mut self) -> &mut Self {
        let out = self.engine.backspace();
        self.text += &out.commit;
        self.preedit = out.preedit;
        if !out.consumed {
            self.text.pop();
        }
        self
    }
    fn blur(&mut self) -> &mut Self {
        let out = self.engine.flush();
        self.text += &out.commit;
        self.preedit = out.preedit;
        self.engine.reset();
        self
    }
    /// What is on screen, composing text included.
    fn shown(&self) -> String {
        format!("{}{}", self.text, self.preedit)
    }
}

fn typed(keys: &str) -> String {
    Doc::new().keys(keys).blur().text.clone()
}

fn is_mark(c: char) -> bool {
    matches!(c, '\u{0BBE}'..='\u{0BCD}' | '\u{0BD7}')
}

fn orphan(text: &str) -> bool {
    let mut previous = ' ';
    text.chars().any(|c| {
        let bad = is_mark(c) && !('க'..='ஹ').contains(&previous);
        previous = c;
        bad
    })
}

// ---- combinations ---------------------------------------------------------

#[test]
fn prefix_vowels_reorder() {
    assert_eq!(typed("nf"), "\u{0B95}\u{0BC6}");
    assert_eq!(typed("Nf"), "\u{0B95}\u{0BC7}");
    assert_eq!(typed("if"), "\u{0B95}\u{0BC8}");
}

#[test]
fn split_vowels_are_single_code_points() {
    assert_eq!(typed("nfh"), "\u{0B95}\u{0BCA}");
    assert_eq!(typed("Nfh"), "\u{0B95}\u{0BCB}");
    assert_eq!(typed("nfs"), "\u{0B95}\u{0BCC}");
    assert_eq!(typed("xs"), "\u{0B94}");
}

#[test]
fn au_is_reread_when_a_sign_follows() {
    assert_eq!(typed("ntsp"), "வெளி");
    assert_eq!(typed("nt;ss;k"), "வெள்ளம்");
    assert_eq!(typed("xsp"), "ஒளி");
    assert_eq!(typed("nfsjk;d"), "கௌதமன்");
}

#[test]
fn h_is_either_aa_or_ra() {
    assert_eq!(typed("fh"), "கா");
    assert_eq!(typed("hp"), "ரி");
    assert_eq!(typed("fhp"), "கரி");
    assert_eq!(typed("fhhp"), "காரி");
    assert_eq!(typed("f;u"), "கர்");
    assert_eq!(typed("nfhp"), "கெரி");
}

#[test]
fn pulli_is_typed_before_its_letter() {
    for (key, letter) in "fqr[Qlzjedgkauystow`\\]".chars().zip("கஙசஜஞடணதநனபமயரலளவழறஹஷஸ".chars()) {
        assert_eq!(typed(&format!(";{key}")), format!("{letter}\u{0BCD}"), "{key}");
    }
    assert_eq!(typed("jkp;o"), "தமிழ்");
    assert_eq!(typed("nf;ff"), "கெக்க", "the pulli belongs to the next letter");
    assert_eq!(typed("f; "), "க ", "a pulli without a letter is dropped");
}

#[test]
fn uu_hooks() {
    for (keys, want) in [("Jh", "தூ"), ("J}", "தூ"), ("G+", "பூ"), ("Gh", "பூ"), ("Eh", "நூ"), ("Qc", "ஞு"), ("Qc}", "ஞூ"), ("[{", "ஜு"), ("[_", "ஜூ")] {
        assert_eq!(typed(keys), want, "{keys}");
    }
}

#[test]
fn ksha_and_sri() {
    assert_eq!(typed(";f\\"), "க்ஷ");
    assert_eq!(typed(";f\\p"), "க்ஷி");
    assert_eq!(typed(";fn\\"), "க்ஷெ");
    assert_eq!(typed(";fn\\h"), "க்ஷொ");
    assert_eq!(typed(";]uP"), "ஸ்ரீ");
}

// ---- backspace ------------------------------------------------------------

#[test]
fn backspace_steps_back_one_key_at_a_time() {
    let mut d = Doc::new();
    d.keys("nfh");
    assert_eq!(d.shown(), "கொ");
    assert_eq!(d.backspace().shown(), "கெ");
    assert_eq!(d.backspace().shown(), "\u{a0}ெ");
    assert_eq!(d.backspace().shown(), "");
    assert!(!d.engine.is_composing());
}

#[test]
fn backspace_cancels_pending_prefix() {
    for prefix in ["n", "N", "i", ";"] {
        let mut d = Doc::containing("அ");
        d.keys(prefix).backspace();
        assert_eq!(d.shown(), "அ");
        assert_eq!(d.keys("f").blur().text, "அக", "prefix must not come back");
    }
}

#[test]
fn backspace_with_nothing_composing_goes_to_the_app() {
    let mut d = Doc::containing("கி");
    assert!(!d.engine.backspace().consumed);
    assert_eq!(d.backspace().backspace().text, "");
}

#[test]
fn retyping_a_sign_after_backspacing_into_the_document() {
    let mut d = Doc::containing("கி");
    d.backspace(); // the app removes ி
    assert_eq!(d.keys("h").blur().text, "கா");
}

#[test]
fn backspace_after_reread() {
    let mut d = Doc::new();
    d.keys("ntsp").backspace();
    assert_eq!(d.shown(), "வெள");
    assert_eq!(d.backspace().shown(), "வெ");
}

// ---- edges ----------------------------------------------------------------

#[test]
fn orphan_prefix_is_dropped() {
    assert_eq!(typed("n"), "");
    assert_eq!(typed("n "), " ");
    assert_eq!(typed("n1"), "1");
    assert_eq!(typed("nm"), "அ");
    assert_eq!(typed("nF"), "கு");
    assert_eq!(typed("nNf"), "கே", "a second prefix replaces the first");
}

#[test]
fn signs_never_stand_alone_when_context_is_known() {
    assert_eq!(typed("p"), "");
    assert_eq!(typed(" ;"), " ");
    assert_eq!(typed("mp"), "அ");
    assert_eq!(typed("fpp"), "கி");
    assert_eq!(typed("n;"), "");
}

#[test]
fn unknown_context_follows_the_layout_policy() {
    let mut d = Doc::new();
    d.readable = false;
    assert_eq!(d.keys("p").blur().text, "ி");

    let strict = JSON.replace("\"unknownContext\": \"accept\"", "\"unknownContext\": \"reject\"");
    let mut d = Doc::with(Arc::new(Layout::from_json(&strict).unwrap()));
    d.readable = false;
    assert_eq!(d.keys("p").blur().text, "");
}

#[test]
fn keys_outside_the_layout_pass_through_after_committing() {
    let mut e = Engine::new(layout());
    e.process('f');
    let out = e.process(' ');
    assert_eq!((out.commit.as_str(), out.preedit.as_str(), out.consumed), ("க", "", false));
    let mut e = Engine::new(layout());
    e.process('f');
    let out = e.process('\r');
    assert_eq!((out.commit.as_str(), out.consumed), ("க", false));
}

#[test]
fn spreadsheet_input() {
    assert_eq!(typed("="), "=", "a cell must be able to start a formula");
    assert_eq!(typed("-12.5"), "-12.5");
    assert_eq!(typed("nkh;jj;k: 1>250"), "மொத்தம்: 1,250");
}

#[test]
fn braces_and_underscore_are_only_signs_where_they_can_be() {
    assert_eq!(typed("{f}"), "{க}");
    assert_eq!(typed("f_1"), "க_1");
}

#[test]
fn moved_typewriter_punctuation() {
    assert_eq!(typed("@>|"), ";,'");
}

#[test]
fn physical_keys_ignore_the_latin_layout() {
    let l = layout();
    assert_eq!(l.physical_char(0x10, false, false), Some('q'));
    assert_eq!(l.physical_char(0x10, false, true), Some('Q'));
    assert_eq!(l.physical_char(0x10, true, true), Some('q'));
    assert_eq!(l.physical_char(0x27, false, true), Some(';'), "caps lock leaves punctuation alone");
    assert_eq!(l.physical_char(0x35, true, false), Some('?'));
    assert_eq!(l.physical_char(0x37, false, false), None, "numpad *");
}

// ---- properties -----------------------------------------------------------

/// Small deterministic generator, so failures can be replayed.
struct Rng(u64);
impl Rng {
    fn below(&mut self, n: usize) -> usize {
        self.0 ^= self.0 << 13;
        self.0 ^= self.0 >> 7;
        self.0 ^= self.0 << 17;
        (self.0 % n as u64) as usize
    }
}

#[test]
fn random_typing_never_breaks_the_text() {
    let shared = layout();
    let keys: Vec<char> = (' '..='~').collect();
    // Keys that move the state machine, hit more often than chance would.
    let hot: Vec<char> = "nNihpP;sfF\\xQc}{_+[".chars().collect();
    let mut rng = Rng(0x004B_414C_4153);
    for round in 0..20_000 {
        let mut d = Doc::with(shared.clone());
        let mut log = String::new();
        for _ in 0..12 {
            match rng.below(10) {
                0 | 1 => {
                    log.push('⌫');
                    d.backspace();
                }
                2 => {
                    log.push('|');
                    d.blur();
                }
                3..=6 => {
                    let c = hot[rng.below(hot.len())];
                    log.push(c);
                    d.key(c);
                }
                _ => {
                    let c = keys[rng.below(keys.len())];
                    log.push(c);
                    d.key(c);
                }
            }
            assert!(!orphan(&d.text), "round {round}: orphan mark after {log}: {:?}", d.text);
            assert!(is_nfc(&d.text), "round {round}: not NFC after {log}: {:?}", d.text);
            assert!(d.text.chars().all(|c| c.is_ascii() || ('\u{0B80}'..='\u{0BFF}').contains(&c)));
        }
        d.blur();
        assert!(!orphan(&d.text) && is_nfc(&d.text), "round {round}: {log}: {:?}", d.text);
        assert!(!d.engine.is_composing());
    }
}

/// Every sequence of up to four keys that can interact, plus backspace.
#[test]
fn all_short_sequences_are_sound() {
    let shared = layout();
    let keys: Vec<char> = "nNihpP;sfF\\xQcG+}{_m \u{8}".chars().collect();
    let n = keys.len();
    for code in 0..n.pow(4) {
        let seq: Vec<char> = (0..4).map(|i| keys[code / n.pow(i) % n]).collect();
        let mut d = Doc::with(shared.clone());
        for &c in &seq {
            if c == '\u{8}' { d.backspace() } else { d.key(c) };
            assert!(!orphan(&d.text), "orphan mark after {seq:?}: {:?}", d.text);
        }
        d.blur();
        assert!(!orphan(&d.text) && is_nfc(&d.text), "{seq:?}: {:?}", d.text);
    }
}

#[test]
fn backspacing_always_empties_the_composition() {
    let shared = layout();
    let hot: Vec<char> = "nNihpP;sfF\\xQc}{_+[".chars().collect();
    let mut rng = Rng(7);
    for _ in 0..5_000 {
        let mut d = Doc::with(shared.clone());
        for _ in 0..6 {
            d.key(hot[rng.below(hot.len())]);
        }
        for _ in 0..8 {
            if !d.engine.is_composing() {
                break;
            }
            d.backspace();
        }
        assert!(!d.engine.is_composing() && d.preedit.is_empty());
    }
}

// ---- layout file ----------------------------------------------------------

#[test]
fn layout_is_data_not_code() {
    let changed = JSON.replace(r#""f": {"type": "base", "base": "க"}"#, r#""f": {"type": "base", "base": "ப"}"#);
    assert_ne!(changed, JSON);
    let mut d = Doc::with(Arc::new(Layout::from_json(&changed).unwrap()));
    assert_eq!(d.keys("nfh").blur().text, "பொ");
}

#[test]
fn bad_layouts_are_refused() {
    let swap = |a: &str, b: &str| {
        let s = JSON.replacen(a, b, 1);
        assert_ne!(s, JSON, "pattern {a} not found");
        Layout::from_json(&s).unwrap_err().to_string()
    };
    assert!(swap("\"schemaVersion\": 1", "\"schemaVersion\": 9").contains("schemaVersion"));
    assert!(swap("\"toSign\": \"ொ\"", "\"toSign\": \"\u{0BC6}\u{0BBE}\"").contains("precomposed"));
    assert!(swap(r#""base": "க""#, r#""base": "k""#).contains("not a Tamil letter"));
    assert!(swap("\"unknownContext\"", "\"unknownContxt\"").contains("unknownContxt"));
    assert!(Layout::from_json(&format!("\u{feff}{JSON}")).is_ok(), "a BOM is tolerated");
}

#[test]
fn legends() {
    let l = layout();
    assert_eq!(l.legend('f').as_deref(), Some("க"));
    assert_eq!(l.legend('F').as_deref(), Some("கு"));
    assert_eq!(l.legend('n').as_deref(), Some("◌ெ"));
    assert_eq!(l.legend('1'), None);
}
