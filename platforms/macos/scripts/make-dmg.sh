#!/bin/bash
# Puts the built app into a disk image on the Desktop. Run build.sh first.
#   ./make-dmg.sh
# For other people's Macs, build with SIGN_ID set, then also set it here
# together with NOTARY_PROFILE (see docs/BUILD.md).
set -euo pipefail
mac=$(cd "$(dirname "$0")/.." && pwd)
name="Kalas_Tamil (OT)"
app="$mac/dist/KalasTamilTypewriter.app"
out="${OUT:-$HOME/Desktop/$name.dmg}"
[ -d "$app" ] || { echo "Run build.sh first."; exit 1; }

stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
ditto "$app" "$stage/$name.app"
ln -s "/Library/Input Methods" "$stage/Input Methods"
for pdf in "$mac/../../docs/$name.pdf" "$HOME/Desktop/$name.pdf" "$HOME/Downloads/$name.pdf"; do
    if [ -f "$pdf" ]; then cp "$pdf" "$stage/"; break; fi
done
# The byte order mark makes TextEdit read the file as UTF-8.
{ printf '\357\273\277'; cat <<'TEXT'; } > "$stage/Install - Read me.txt"
Kalas_Tamil (OT) - தமிழ் பழைய தட்டச்சு

1. "Kalas_Tamil (OT)" ஐ "Input Methods" folder மீது இழுத்து விடவும். Mac கடவுச்சொல் கேட்கும்.
2. Sign out செய்து மீண்டும் sign in செய்யவும்.
3. System Settings > Keyboard > Input Sources > Edit > + > Tamil > Kalas_Tamil (OT) > Add.
4. Globe key அல்லது Control+Space அழுத்தி மாறவும்.

1. Drag "Kalas_Tamil (OT)" onto the "Input Methods" folder. Your Mac asks for a password.
2. Sign out and sign in again.
3. System Settings > Keyboard > Input Sources > Edit > + > Tamil > Kalas_Tamil (OT) > Add.
4. Switch with the Globe key or Control+Space.

Remove: delete it from /Library/Input Methods, then sign out and in.
connect.kalas@gmail.com
TEXT

rm -f "$out"
hdiutil create -volname "$name" -srcfolder "$stage" -format UDZO -ov "$out"
if [ -n "${SIGN_ID:-}" ]; then
    codesign --sign "$SIGN_ID" --timestamp "$out"
    if [ -n "${NOTARY_PROFILE:-}" ]; then
        xcrun notarytool submit "$out" --keychain-profile "$NOTARY_PROFILE" --wait
        xcrun stapler staple "$out"
    fi
fi
echo "Created: $out"
