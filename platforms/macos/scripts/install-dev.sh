#!/bin/bash
# Installs the built app for the current user and registers it.
set -euo pipefail
mac=$(cd "$(dirname "$0")/.." && pwd)
name=KalasTamilTypewriter
folder="$HOME/Library/Input Methods"
target="$folder/Kalas_Tamil (OT).app"
killall "$name" 2>/dev/null || true
mkdir -p "$folder"
[ -d "$target" ] && update=yes || update=no
# The second path is the name used before version 0.1.1.
rm -rf "$target" "$folder/$name.app"
ditto "$mac/dist/$name.app" "$target"
# Registering again on every update adds duplicate entries to the Input Sources
# list until the next sign-in, so do it for a new install only.
[ $update = yes ] || "$target/Contents/MacOS/$name" --register || true
echo "Installed: $target"
echo "If it is not in the globe menu: System Settings > Keyboard > Text Input > Edit > + > Tamil."
echo "Now sign out and in again."
