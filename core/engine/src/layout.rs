//! Loading and validation of the external layout file.

use serde::Deserialize;
use std::collections::{HashMap, HashSet};
use std::fmt;

const SCHEMA_VERSION: u32 = 1;
/// Longest base or sign allowed, in UTF-16 units. Keeps the FFI buffers bounded.
const MAX_PART: usize = 8;
const RUPEE: char = '\u{20B9}';

#[derive(Debug)]
pub enum LayoutError {
    Json(serde_json::Error),
    Invalid(String),
}

impl fmt::Display for LayoutError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::Json(e) => write!(f, "layout is not valid JSON: {e}"),
            Self::Invalid(m) => write!(f, "layout is invalid: {m}"),
        }
    }
}
impl std::error::Error for LayoutError {}

#[derive(Debug, Clone, Deserialize)]
#[serde(tag = "type", rename_all = "lowercase", deny_unknown_fields)]
pub(crate) enum Key {
    /// A consonant that can take a sign.
    Base { base: String },
    /// An independent vowel or aytham.
    Vowel { base: String },
    /// One key that already carries its sign (F = கு).
    Syllable { base: String, sign: String },
    /// A sign typed before its consonant (n = ெ).
    Prefix {
        sign: String,
        /// Joins only these ready-made syllables (: before டு = டூ). Empty
        /// means it joins any consonant.
        #[serde(default)]
        only: Vec<String>,
        /// Text to type if nothing it can join follows. Without it the sign
        /// is dropped.
        #[serde(rename = "else")]
        otherwise: Option<String>,
    },
    /// A sign typed after its consonant (h = ா).
    Suffix {
        sign: String,
        /// Consonant this key stands for where a sign is impossible (h = ர).
        #[serde(rename = "asBase")]
        as_base: Option<String>,
        /// Following keys that prove the key meant `asBase` (h p = ரி).
        #[serde(rename = "splitOn", default)]
        split_on: Vec<char>,
    },
    /// Plain text, usually punctuation.
    Literal { text: String },
}

#[derive(Debug, Clone, Deserialize)]
#[serde(rename_all = "camelCase", deny_unknown_fields)]
pub(crate) struct Combo {
    #[serde(default, rename = "note")]
    _note: String,
    pub key: char,
    /// Bases this applies to. Absent means any consonant.
    pub bases: Option<Vec<String>>,
    /// Current sign; "" means none yet.
    pub sign: Vec<String>,
    pub to_base: Option<String>,
    pub to_sign: Option<String>,
    #[serde(default)]
    pub split_on: Vec<char>,
    /// Undone unless another combo follows directly.
    #[serde(default)]
    pub transient: bool,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Deserialize)]
#[serde(rename_all = "lowercase")]
pub(crate) enum UnknownContext {
    Accept,
    Reject,
}

#[derive(Debug, Deserialize)]
#[serde(rename_all = "camelCase", deny_unknown_fields)]
struct Policy {
    unknown_context: UnknownContext,
}

#[derive(Debug, Deserialize)]
#[serde(rename_all = "camelCase", deny_unknown_fields)]
struct PhysicalRow {
    first_scan: u32,
    plain: String,
    shift: String,
}

#[derive(Debug, Deserialize)]
#[serde(rename_all = "camelCase", deny_unknown_fields)]
struct RawLayout {
    schema_version: u32,
    id: String,
    name: String,
    #[serde(rename = "author")]
    _author: String,
    policy: Policy,
    keys: HashMap<char, Key>,
    combos: Vec<Combo>,
    physical_rows: Vec<PhysicalRow>,
    /// Used only by the Android touch keyboard, which reads it itself.
    #[serde(default, rename = "touch")]
    _touch: serde_json::Value,
}

/// A validated, immutable layout. Cheap to share between engines with `Arc`.
#[derive(Debug)]
pub struct Layout {
    pub id: String,
    pub name: String,
    pub(crate) keys: HashMap<char, Key>,
    pub(crate) combos: Vec<Combo>,
    pub(crate) unknown_context: UnknownContext,
    /// Last characters of all consonants: a sign may follow one of these.
    pub(crate) consonant_ends: HashSet<char>,
    physical: HashMap<u32, (char, char)>,
}

impl Layout {
    pub fn from_json(json: &str) -> Result<Self, LayoutError> {
        // Editors on Windows like to add a byte order mark.
        let json = json.strip_prefix('\u{feff}').unwrap_or(json);
        let raw: RawLayout = serde_json::from_str(json).map_err(LayoutError::Json)?;
        validate(&raw)?;

        let mut consonant_ends = HashSet::new();
        for key in raw.keys.values() {
            if let Key::Base { base } = key {
                consonant_ends.extend(base.chars().last());
            }
        }
        let mut physical = HashMap::new();
        for row in &raw.physical_rows {
            for (i, pair) in row.plain.chars().zip(row.shift.chars()).enumerate() {
                physical.insert(row.first_scan + i as u32, pair);
            }
        }
        Ok(Self {
            id: raw.id,
            name: raw.name,
            keys: raw.keys,
            combos: raw.combos,
            unknown_context: raw.policy.unknown_context,
            consonant_ends,
            physical,
        })
    }

    /// Character for a physical key, independent of the user's Latin layout.
    /// `scan` is a set-1 scan code (Windows) or evdev code (Android); the two
    /// agree for the main block.
    pub fn physical_char(&self, scan: u32, shift: bool, caps: bool) -> Option<char> {
        let &(plain, shifted) = self.physical.get(&scan)?;
        let upper = shift ^ (caps && plain.is_ascii_alphabetic());
        Some(if upper { shifted } else { plain })
    }

    /// Text to print on a key cap, or `None` for a key the layout leaves alone.
    pub fn legend(&self, key: char) -> Option<String> {
        Some(match self.keys.get(&key)? {
            Key::Base { base } | Key::Vowel { base } => base.clone(),
            Key::Syllable { base, sign } => format!("{base}{sign}"),
            Key::Prefix { sign, .. } | Key::Suffix { sign, .. } => format!("\u{25CC}{sign}"),
            Key::Literal { text } => text.clone(),
        })
    }

    pub(crate) fn accepts_sign_after(&self, c: char) -> bool {
        self.consonant_ends.contains(&c)
    }
}

fn validate(raw: &RawLayout) -> Result<(), LayoutError> {
    let bad = |m: String| Err(LayoutError::Invalid(m));
    if raw.schema_version != SCHEMA_VERSION {
        return bad(format!("schemaVersion {} is not supported (expected {SCHEMA_VERSION})", raw.schema_version));
    }
    for (c, key) in &raw.keys {
        if !c.is_ascii_graphic() {
            return bad(format!("key {c:?} is not a printable ASCII character"));
        }
        let at = format!("key {c:?}");
        match key {
            Key::Base { base } | Key::Vowel { base } => check_base(&at, base)?,
            Key::Syllable { base, sign } => {
                check_base(&at, base)?;
                check_sign(&at, sign)?;
            }
            Key::Prefix { sign, only, otherwise } => {
                check_sign(&at, sign)?;
                if only.iter().any(|s| s.is_empty() || !s.chars().all(is_tamil)) {
                    return bad(format!("{at}: only must list Tamil syllables"));
                }
                if let Some(t) = otherwise {
                    if t.is_empty() || t.len() > MAX_PART || !t.chars().all(|c| c.is_ascii_graphic()) {
                        return bad(format!("{at}: else must be 1-{MAX_PART} ASCII characters"));
                    }
                }
            }
            Key::Suffix { sign, as_base, split_on } => {
                check_sign(&at, sign)?;
                if let Some(b) = as_base {
                    check_base(&at, b)?;
                } else if !split_on.is_empty() {
                    return bad(format!("{at}: splitOn needs asBase"));
                }
                check_split(&at, split_on, &raw.keys)?;
            }
            Key::Literal { text } => {
                if text.is_empty() || text.encode_utf16().count() > MAX_PART || !text.chars().all(|c| c.is_ascii_graphic() || is_tamil(c) || c == RUPEE) {
                    return bad(format!("{at}: literal must be 1-{MAX_PART} ASCII or Tamil characters, or the rupee sign"));
                }
            }
        }
    }
    let mut seen = HashSet::new();
    for (i, c) in raw.combos.iter().enumerate() {
        let at = format!("combo #{} ({:?})", i + 1, c.key);
        if !c.key.is_ascii_graphic() {
            return bad(format!("{at}: key is not printable ASCII"));
        }
        if c.sign.is_empty() || (c.to_base.is_none() && c.to_sign.is_none()) {
            return bad(format!("{at}: needs a sign list and toBase or toSign"));
        }
        if let Some(b) = &c.to_base {
            check_base(&at, b)?;
        }
        for s in c.sign.iter().chain(&c.to_sign).filter(|s| !s.is_empty()) {
            check_sign(&at, s)?;
        }
        check_split(&at, &c.split_on, &raw.keys)?;
        if !c.split_on.is_empty() && !matches!(raw.keys.get(&c.key), Some(Key::Base { .. })) {
            return bad(format!("{at}: splitOn needs a key that is itself a consonant"));
        }
        let any = vec!["*".to_string()];
        for b in c.bases.as_ref().unwrap_or(&any) {
            for s in &c.sign {
                if !seen.insert((c.key, b.clone(), s.clone())) {
                    return bad(format!("{at}: duplicates an earlier combo"));
                }
            }
        }
    }
    for r in &raw.physical_rows {
        if r.plain.chars().count() != r.shift.chars().count() {
            return bad(format!("physical row {} has unequal plain and shift lengths", r.first_scan));
        }
    }
    Ok(())
}

fn check_split(at: &str, on: &[char], keys: &HashMap<char, Key>) -> Result<(), LayoutError> {
    match on.iter().find(|c| !matches!(keys.get(c), Some(Key::Suffix { .. }))) {
        Some(c) => Err(LayoutError::Invalid(format!("{at}: splitOn {c:?} is not a suffix key"))),
        None => Ok(()),
    }
}

fn check_base(at: &str, s: &str) -> Result<(), LayoutError> {
    let ok = s.chars().next().is_some_and(|c| is_tamil(c) && !is_mark(c))
        && s.chars().all(is_tamil)
        && s.encode_utf16().count() <= MAX_PART;
    if ok { Ok(()) } else { Err(LayoutError::Invalid(format!("{at}: {s:?} is not a Tamil letter"))) }
}

/// A sign must be exactly one code point. That rules out the decomposed forms
/// (ெ + ா and friends), so output is NFC by construction.
fn check_sign(at: &str, s: &str) -> Result<(), LayoutError> {
    let mut it = s.chars();
    match (it.next(), it.next()) {
        (Some(c), None) if is_mark(c) && c != '\u{0BD7}' => Ok(()),
        _ => Err(LayoutError::Invalid(format!("{at}: {s:?} is not a single precomposed Tamil sign"))),
    }
}

fn is_tamil(c: char) -> bool {
    ('\u{0B80}'..='\u{0BFF}').contains(&c)
}

fn is_mark(c: char) -> bool {
    matches!(c, '\u{0BBE}'..='\u{0BC2}' | '\u{0BC6}'..='\u{0BC8}' | '\u{0BCA}'..='\u{0BCD}' | '\u{0BD7}')
}
