#!/bin/bash
# Xcode build phase: compiles the shared engine for the device or simulator.
set -euo pipefail
root=$(cd "$PROJECT_DIR/../.." && pwd)
case "$PLATFORM_NAME" in
    iphoneos) target=aarch64-apple-ios ;;
    iphonesimulator) target=aarch64-apple-ios-sim ;;
    *) echo "error: unsupported platform $PLATFORM_NAME"; exit 1 ;;
esac
# A clean environment: Xcode's SDKROOT would break Rust's own build scripts.
run() {
    env -i HOME="$HOME" PATH="$HOME/.cargo/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin" \
        ${DEVELOPER_DIR:+DEVELOPER_DIR="$DEVELOPER_DIR"} IPHONEOS_DEPLOYMENT_TARGET="$IPHONEOS_DEPLOYMENT_TARGET" "$@"
}
run bash -c 'command -v cargo' > /dev/null || { echo "error: install Rust from https://rustup.rs first"; exit 1; }
run rustup target add $target
run cargo rustc --release --manifest-path "$root/Cargo.toml" -p kalas-tamil-ffi --lib --crate-type staticlib --target $target
mkdir -p "$TARGET_TEMP_DIR"
cp "$root/target/$target/release/libkalas_tamil_core.a" "$TARGET_TEMP_DIR/"
