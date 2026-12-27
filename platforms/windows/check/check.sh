#!/bin/sh
# Compiles and links the Windows adapter on Linux or macOS (pip install ziglang)
# against a stand-in for the engine. A smoke test for editing away from
# Windows; the DLL it makes is thrown away.
set -e
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
sed -n 's/^[a-zA-Z].*\(kte_[a-z_]*\)(.*;$/void \1(void) {}/p' ../../core/ffi/include/kalas_tamil_core.h > "$tmp/engine.c"
for target in x86_64-windows-gnu x86-windows-gnu; do
    python3 -m ziglang cc -target "$target" -c "$tmp/engine.c" -o "$tmp/engine.obj"
    objects="$tmp/engine.obj"
    for f in src/*.cpp; do
        o="$tmp/$(basename "$f").obj"
        python3 -m ziglang c++ -target "$target" -std=c++17 -Wall -Wextra -DUNICODE -D_UNICODE \
            -include check/mingw_compat.h -I../../core/ffi/include -c "$f" -o "$o"
        objects="$objects $o"
    done
    python3 -m ziglang c++ -target "$target" -shared $objects src/kalas_tamil.def \
        -lole32 -loleaut32 -luuid -ladvapi32 -luser32 -o "$tmp/KalasTamilTypewriter.dll"
    echo "$target: ok"
done
[ -z "$KEEP" ] || cp "$tmp/KalasTamilTypewriter.dll" "$KEEP"
