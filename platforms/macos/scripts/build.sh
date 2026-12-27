#!/bin/bash
# Builds KalasTamilTypewriter.app into platforms/macos/dist.
#   ./build.sh                                  ad hoc signature, for this Mac only
#   ARCHS="arm64 x86_64" ./build.sh             universal; needs an Xcode whose Swift
#                                               libraries still include x86_64
#   SIGN_ID="Developer ID Application: ..." ./build.sh   for distribution
# Needs: Xcode command line tools; rustup target add aarch64-apple-darwin x86_64-apple-darwin
set -euo pipefail
mac=$(cd "$(dirname "$0")/.." && pwd)
root=$(cd "$mac/../.." && pwd)
export MACOSX_DEPLOYMENT_TARGET=12.0
app="$mac/dist/KalasTamilTypewriter.app"
work="$mac/build"
rm -rf "$app" "$work"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$work"

for arch in ${ARCHS:-$(uname -m)}; do
    [ $arch = arm64 ] && rust=aarch64-apple-darwin || rust=x86_64-apple-darwin
    cargo build --release --manifest-path "$root/Cargo.toml" -p kalas-tamil-ffi --target $rust
    # Name the archive itself: -lkalas_tamil_core would prefer the .dylib beside it.
    xcrun swiftc -O -swift-version 5 -module-name KalasTamilTypewriter \
        -target $arch-apple-macos$MACOSX_DEPLOYMENT_TARGET \
        -import-objc-header "$root/core/ffi/include/kalas_tamil_core.h" \
        "$mac"/Sources/*.swift "$root/target/$rust/release/libkalas_tamil_core.a" \
        -framework Cocoa -framework Carbon -framework InputMethodKit \
        -o "$work/KalasTamilTypewriter-$arch"
done
lipo -create "$work"/KalasTamilTypewriter-* -output "$app/Contents/MacOS/KalasTamilTypewriter"

cp "$mac/Resources/Info.plist" "$app/Contents/"
cp "$root/layout/tamil-old-typewriter.json" "$root/assets/kalas-tamil.icns" "$root/assets/menu-icon.tiff" "$app/Contents/Resources/"
printf 'APPL????' > "$app/Contents/PkgInfo"
plutil -lint "$app/Contents/Info.plist"

if [ -n "${SIGN_ID:-}" ]; then
    codesign --force --options runtime --timestamp --sign "$SIGN_ID" "$app"
else
    codesign --force --sign - "$app"
fi
codesign --verify --strict --verbose=2 "$app"
echo "Built $app"
