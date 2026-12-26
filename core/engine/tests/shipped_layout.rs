//! The layout that ships: Tamil Old Typewriter.
use kalas_tamil_engine::{Context, Engine, Layout};
use std::sync::Arc;
use unicode_normalization::is_nfc;

const JSON: &str = include_str!("../../../layout/tamil-old-typewriter.json");

fn type_into(layout: &Arc<Layout>, keys: &str) -> String {
    let mut engine = Engine::new(layout.clone());
    engine.set_context(Context::Start);
    let mut text = String::new();
    for ch in keys.chars() {
        let out = engine.process(ch);
        text += &out.commit;
        if !out.consumed {
            text.push(ch);
        }
    }
    text + &engine.flush().commit
}

fn typed(keys: &str) -> String {
    type_into(&Arc::new(Layout::from_json(JSON).unwrap()), keys)
}

/// Texts come from an independent Bamini converter, rewritten key by key.
#[test]
fn matches_reference_words() {
    let vectors: serde_json::Value = serde_json::from_str(include_str!("vectors.json")).unwrap();
    let mut failures = Vec::new();
    for v in vectors.as_array().unwrap() {
        let (keys, want) = (v["keys"].as_str().unwrap(), v["text"].as_str().unwrap());
        let got = typed(keys);
        if got != want {
            failures.push(format!("{keys}: wanted {want}, got {got}"));
        }
    }
    assert!(failures.is_empty(), "{failures:#?}");
}

#[test]
fn typewriter_keys() {
    for (keys, want) in [
        ("o", "டி"), ("O", "டீ"), ("H", "ழ"), (";H", "ழ்"), ("G", "ழு"), ("q", "ணு"), ("T", "கூ"), ("N", "சூ"),
        (";f", "க்"), ("bf", "கெ"), ("nf", "கே"), ("if", "கை"), ("bfh", "கொ"), ("nfh", "கோ"), ("bfs", "கௌ"),
        ("[g", "பு"), ("{g", "பூ"), ("[t", "வு"), ("[a", "யு"), ("{a", "யூ"), ("[g}", "பூ"), ("f[g", "கபு"), ("f[m", "கஅ"), ("f[ ", "க "), ("J}", "தூ"), (":L", "டூ"), (":K", "மூ"), (":U", "ரூ"), (":G", "ழூ"), ("L}", "டூ"), ("L: ", "டு: "),
        ("[$", "ஜு"), ("$%", "ஜ%"), ("$^", "ஜூ"), ("Z", "ஷ"), ("Z^", "ஷூ"), ("&", "&"), ("A500", "₹500"), ("fB", "க@"), (";A", "₹"), ("!^", "ஸூ"), ("$^;d", "ஜூன்"), ("50%", "50%"), ("f%", "க%"), (";fZ", "க்ஷ"), ("p\\", "க்ஷி"), ("_", "ஸ்ரீ"), ("jpk;H", "தமிழ்"), ("btps", "வெளி"), ("fhpu", "காரி"), ("fhph", "காரி"),
        ("=", "="), ("f: ", "க: "), ("pu", "ரி"), ("Pu", "ரீ"), ("pl", "டி"), (";h", "ர்"), ("fpm", "கஅ"), ("fp ", "க "), ("10:30", "10:30"), (":F", ":கு"), (":f", ":க"), ("12", "12"), ("b ", " "), ("f; ", "க "),
    ] {
        assert_eq!(typed(keys), want, "{keys}");
    }
}

#[test]
fn all_short_sequences_are_sound() {
    let layout = Arc::new(Layout::from_json(JSON).unwrap());
    let keys: Vec<char> = "bni;hpP[{}:sfFH\\^Zx_m$ ".chars().collect();
    let n = keys.len();
    for code in 0..n.pow(4) {
        let seq: String = (0..4).map(|i| keys[code / n.pow(i) % n]).collect();
        let text = type_into(&layout, &seq);
        let mut previous = ' ';
        for c in text.chars() {
            let mark = matches!(c, '\u{0BBE}'..='\u{0BCD}');
            assert!(!mark || ('க'..='ஹ').contains(&previous), "loose mark after {seq:?}: {text:?}");
            previous = c;
        }
        assert!(is_nfc(&text), "{seq:?}: {text:?}");
    }
}

/// The reported bug: க ; looked like க் before the next letter was typed.
#[test]
fn a_waiting_pulli_never_touches_the_letter_before() {
    let mut engine = Engine::new(Arc::new(Layout::from_json(JSON).unwrap()));
    engine.process('f');
    let out = engine.process(';');
    assert_eq!((out.commit.as_str(), out.preedit.as_str(), out.consumed), ("க", "", true));
    assert_eq!(engine.process('f').preedit, "க்");

    for (keys, want) in [
        ("f;f", "கக்"), ("f;m", "கஅ"), ("f;F", "ககு"), ("f;o", "கடி"), ("f;1", "க1"), ("f; ", "க "),
        ("f;pf", "ககி"), ("f;bf", "ககெ"), ("f;", "க"),
    ] {
        assert_eq!(typed(keys), want, "{keys}");
    }
    // Removing க் removes its pulli too, although it was a separate key.
    assert_eq!(engine.backspace().preedit, "");
    assert!(!engine.is_composing());
    engine.process('p');
    assert_eq!(engine.process('u').preedit, "ரி");
    engine.flush();
    engine.process(';');
    assert!(engine.backspace().consumed && !engine.is_composing(), "backspace cancels it");
}
