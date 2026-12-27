//! Try keystrokes in a terminal: cargo run --example type -- 'jpk;H'
use kalas_tamil_engine::{Engine, Layout};
use std::sync::Arc;

fn main() {
    let path = concat!(env!("CARGO_MANIFEST_DIR"), "/../../layout/tamil-old-typewriter.json");
    let layout = Layout::from_json(&std::fs::read_to_string(path).unwrap()).unwrap_or_else(|e| panic!("{e}"));
    let mut engine = Engine::new(Arc::new(layout));
    for keys in std::env::args().skip(1) {
        let mut text = String::new();
        for ch in keys.chars() {
            let out = engine.process(ch);
            text += &out.commit;
            if !out.consumed {
                text.push(ch);
            }
        }
        text += &engine.flush().commit;
        engine.reset();
        println!("{keys}\t{text}");
    }
}
