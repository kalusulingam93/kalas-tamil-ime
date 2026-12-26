//! Kalas_Tamil (OT) engine.
//!
//! Turns typewriter (visual order) keystrokes into Unicode (logical order).
//! It knows nothing about any operating system, and holds no key table: every
//! mapping comes from the JSON file parsed by [`Layout::from_json`].

mod engine;
mod layout;

pub use engine::{Context, Engine, Output};
pub use layout::{Layout, LayoutError};
