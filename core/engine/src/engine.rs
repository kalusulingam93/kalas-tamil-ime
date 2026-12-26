//! The typewriter state machine.
//!
//! Only the syllable being typed is held back as composing text ("preedit").
//! Everything before it has already been committed to the application.

use crate::layout::{Combo, Key, Layout, UnknownContext};
use std::sync::Arc;

/// What stands immediately before the insertion point in the document.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Context {
    /// The application cannot tell us.
    Unknown,
    /// Start of the document, cell or field.
    Start,
    Char(char),
}

/// What the platform adapter must do, in this order: insert `commit`, show
/// `preedit` as composing text, then let the key through if not `consumed`.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct Output {
    pub commit: String,
    pub preedit: String,
    pub consumed: bool,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum Kind {
    /// A prefix sign waiting for its consonant. Never committed as a sign.
    Pending,
    Consonant,
    Vowel,
    /// A sign continuing a consonant that is already in the document.
    Stray,
}

#[derive(Debug, Clone)]
struct Split {
    base: String,
    on: Vec<char>,
}

#[derive(Debug, Clone)]
struct Syllable {
    kind: Kind,
    base: String,
    sign: String,
    split: Option<Split>,
    transient: bool,
    /// For a pending sign: see `Key::Prefix`.
    only: Vec<String>,
    otherwise: Option<String>,
}

impl Syllable {
    fn new(kind: Kind, base: &str, sign: &str) -> Self {
        Self { kind, base: base.into(), sign: sign.into(), split: None, transient: false, only: Vec::new(), otherwise: None }
    }
    fn text(&self) -> String {
        format!("{}{}", self.base, self.sign)
    }
    /// ெ ே ை stand to the left of their letter; other signs go over or after it.
    fn is_left_sign(&self) -> bool {
        matches!(self.sign.as_str(), "\u{0BC6}" | "\u{0BC7}" | "\u{0BC8}")
    }
    /// What to show while composing. A waiting sign must not look as if it
    /// belonged to the letter before it: left signs stand on a no-break
    /// space, the others stay invisible until their letter arrives.
    fn preview(&self) -> String {
        match self.kind {
            Kind::Pending => match &self.otherwise {
                Some(text) => text.clone(),
                None if self.is_left_sign() => format!("\u{00A0}{}", self.sign),
                None => String::new(),
            },
            _ => self.text(),
        }
    }
}

#[derive(Debug, Clone)]
pub struct Engine {
    layout: Arc<Layout>,
    current: Option<Syllable>,
    /// Earlier states of the current syllable, one per keystroke.
    history: Vec<Syllable>,
    context: Context,
}

impl Engine {
    pub fn new(layout: Arc<Layout>) -> Self {
        Self { layout, current: None, history: Vec::new(), context: Context::Unknown }
    }

    pub fn layout(&self) -> &Layout {
        &self.layout
    }

    pub fn is_composing(&self) -> bool {
        self.current.is_some()
    }

    /// Tell the engine what precedes the cursor. Ignored while composing.
    pub fn set_context(&mut self, context: Context) {
        if !self.is_composing() {
            self.context = context;
        }
    }

    /// Whether [`process`](Self::process) would consume `ch`, without side effects.
    pub fn would_consume(&self, ch: char) -> bool {
        self.clone().process(ch).consumed
    }

    /// Handle one typed character (as it would appear on a US QWERTY keyboard).
    pub fn process(&mut self, ch: char) -> Output {
        let mut commit = String::new();
        let consumed = self.step(ch, &mut commit);
        self.output(commit, consumed)
    }

    /// Undo the last keystroke of the current syllable. Not consumed when
    /// nothing is being composed: the application then deletes as usual.
    pub fn backspace(&mut self) -> Output {
        if !self.is_composing() {
            self.context = Context::Unknown;
            return Output::default();
        }
        self.current = self.history.pop();
        // Do not stop at a sign the user cannot see: it would turn up on the
        // next letter.
        if self.current.as_ref().is_some_and(|s| s.preview().is_empty()) {
            self.current = None;
        }
        self.output(String::new(), true)
    }

    /// Finish composing: on focus loss, Enter, arrows, shortcuts and so on.
    /// A prefix sign still waiting for its consonant is discarded.
    pub fn flush(&mut self) -> Output {
        let mut commit = String::new();
        self.commit_current(&mut commit);
        self.output(commit, false)
    }

    /// Forget everything without output, when the application has already
    /// disposed of the composing text.
    pub fn reset(&mut self) {
        self.current = None;
        self.history.clear();
        self.context = Context::Unknown;
    }

    /// True while the composing text is only a prefix sign, which must not be
    /// left behind if the application ends the composition by itself.
    pub fn is_pending(&self) -> bool {
        self.current.as_ref().is_some_and(|s| s.kind == Kind::Pending && s.otherwise.is_none())
    }

    fn output(&self, commit: String, consumed: bool) -> Output {
        let shown = match &self.current {
            Some(s) if s.transient => self.history.last(),
            other => other.as_ref(),
        };
        Output { commit, preedit: shown.map(Syllable::preview).unwrap_or_default(), consumed }
    }

    fn step(&mut self, ch: char, commit: &mut String) -> bool {
        let layout = Arc::clone(&self.layout);

        if self.apply_combo(&layout, ch) {
            return true;
        }
        if self.current.as_ref().is_some_and(|s| s.transient) {
            self.current = self.history.pop();
            if self.apply_combo(&layout, ch) {
                return true;
            }
        }
        // The previous key turns out to have started a new syllable.
        if let Some(split) = self.current.as_ref().and_then(|s| s.split.clone()) {
            if split.on.contains(&ch) {
                self.current = self.history.pop();
                self.commit_current(commit);
                self.start(Syllable::new(Kind::Consonant, &split.base, ""));
            }
        }

        let Some(key) = layout.keys.get(&ch) else {
            self.commit_current(commit);
            self.context = if ch.is_control() { Context::Unknown } else { Context::Char(ch) };
            return false;
        };
        match key {
            Key::Prefix { sign, only, otherwise } => {
                self.commit_current(commit);
                let mut waiting = Syllable::new(Kind::Pending, "", sign);
                waiting.only = only.clone();
                waiting.otherwise = otherwise.clone();
                self.start(waiting);
            }
            Key::Base { base } => match &self.current {
                Some(s) if s.kind == Kind::Pending && s.only.is_empty() => {
                    let next = Syllable::new(Kind::Consonant, base, &s.sign);
                    self.advance(next);
                }
                _ => {
                    self.commit_current(commit);
                    self.start(Syllable::new(Kind::Consonant, base, ""));
                }
            },
            Key::Vowel { base } => {
                self.commit_current(commit);
                self.start(Syllable::new(Kind::Vowel, base, ""));
            }
            Key::Syllable { base, sign } => match &self.current {
                Some(s) if s.kind == Kind::Pending && s.only.contains(&format!("{base}{sign}")) => {
                    let next = Syllable::new(Kind::Consonant, base, &s.sign);
                    self.advance(next);
                }
                _ => {
                    self.commit_current(commit);
                    self.start(Syllable::new(Kind::Consonant, base, sign));
                }
            },
            Key::Suffix { sign, as_base, .. } => self.suffix(&layout, ch, sign, as_base.as_deref(), commit),
            Key::Literal { text } => {
                self.commit_current(commit);
                self.emit(text, commit);
            }
        }
        true
    }

    fn suffix(&mut self, layout: &Layout, ch: char, sign: &str, as_base: Option<&str>, commit: &mut String) {
        if let Some(s) = self.current.as_ref().filter(|s| s.kind == Kind::Pending) {
            if let (Some(base), true, false) = (as_base, s.only.is_empty(), s.is_left_sign()) {
                // ி then h: ா is impossible here, so h can only be ர.
                let next = Syllable::new(Kind::Consonant, base, &s.sign);
                return self.advance(next);
            }
            self.commit_current(commit);
        }
        let split = key_split(layout, ch);
        let attachable = match &self.current {
            Some(s) if s.kind == Kind::Consonant && s.sign.is_empty() => {
                let mut next = Syllable::new(Kind::Consonant, &s.base, sign);
                next.split = split;
                return self.advance(next);
            }
            Some(_) => false,
            None => match self.context {
                Context::Char(c) => layout.accepts_sign_after(c),
                Context::Start => false,
                Context::Unknown => layout.unknown_context == UnknownContext::Accept,
            },
        };
        if attachable {
            if split.is_some() {
                let mut stray = Syllable::new(Kind::Stray, "", sign);
                stray.split = split;
                self.start(stray);
            } else {
                self.emit(sign, commit);
            }
        } else if let Some(base) = as_base {
            self.commit_current(commit);
            self.start(Syllable::new(Kind::Consonant, base, ""));
        }
        // Otherwise the sign has nothing to sit on: swallow the key.
    }

    fn apply_combo(&mut self, layout: &Layout, ch: char) -> bool {
        let Some(cur) = self.current.as_ref().filter(|s| matches!(s.kind, Kind::Consonant | Kind::Vowel)) else {
            return false;
        };
        let matches = |c: &&Combo| {
            c.key == ch
                && c.sign.contains(&cur.sign)
                && match &c.bases {
                    Some(b) => b.contains(&cur.base),
                    // A half-typed form is only completed by a combo naming it.
                    None => cur.kind == Kind::Consonant && !cur.transient,
                }
        };
        let Some(combo) = layout.combos.iter().find(matches) else {
            return false;
        };
        let next = Syllable {
            kind: cur.kind,
            base: combo.to_base.clone().unwrap_or_else(|| cur.base.clone()),
            sign: combo.to_sign.clone().unwrap_or_else(|| cur.sign.clone()),
            split: match (combo.split_on.is_empty(), layout.keys.get(&ch)) {
                (false, Some(Key::Base { base })) => Some(Split { base: base.clone(), on: combo.split_on.clone() }),
                _ => key_split(layout, ch),
            },
            transient: combo.transient,
            only: Vec::new(),
            otherwise: None,
        };
        self.advance(next);
        true
    }

    fn start(&mut self, s: Syllable) {
        self.history.clear();
        self.current = Some(s);
    }

    fn advance(&mut self, next: Syllable) {
        self.history.extend(self.current.replace(next));
    }

    fn commit_current(&mut self, commit: &mut String) {
        if self.current.as_ref().is_some_and(|s| s.transient) {
            self.current = self.history.pop();
        }
        if let Some(s) = self.current.take() {
            match (s.kind, &s.otherwise) {
                (Kind::Pending, Some(text)) => self.emit(text, commit),
                (Kind::Pending, None) => {}
                _ => self.emit(&s.text(), commit),
            }
        }
        self.history.clear();
    }

    fn emit(&mut self, text: &str, commit: &mut String) {
        commit.push_str(text);
        if let Some(c) = text.chars().last() {
            self.context = Context::Char(c);
        }
    }
}

fn key_split(layout: &Layout, ch: char) -> Option<Split> {
    match layout.keys.get(&ch) {
        Some(Key::Suffix { as_base: Some(base), split_on, .. }) if !split_on.is_empty() => {
            Some(Split { base: base.clone(), on: split_on.clone() })
        }
        _ => None,
    }
}
