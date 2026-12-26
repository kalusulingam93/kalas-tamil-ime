#!/bin/bash
# Signed, notarized installer for other people's Macs.
#   SIGN_ID="Developer ID Application: NAME (TEAM)" \
#   INSTALLER_ID="Developer ID Installer: NAME (TEAM)" \
#   NOTARY_PROFILE=kalas ./package.sh
# Create the profile once: xcrun notarytool store-credentials kalas
set -euo pipefail
: "${SIGN_ID:?}" "${INSTALLER_ID:?}" "${NOTARY_PROFILE:?}"
here=$(cd "$(dirname "$0")" && pwd)
mac=$(dirname "$here")
export ARCHS="${ARCHS:-arm64 x86_64}"   # ARCHS=arm64 for Apple silicon only
"$here/build.sh"
stage="$mac/build/root/Library/Input Methods"
mkdir -p "$stage"
ditto "$mac/dist/KalasTamilTypewriter.app" "$stage/Kalas_Tamil (OT).app"
# Otherwise Installer may "update" a developer copy elsewhere on the disk.
pkgbuild --analyze --root "$mac/build/root" "$mac/build/components.plist"
plutil -replace 0.BundleIsRelocatable -bool NO "$mac/build/components.plist"
pkg="$mac/dist/KalasTamilTypewriter-0.1.0.pkg"
pkgbuild --root "$mac/build/root" --component-plist "$mac/build/components.plist" \
    --scripts "$here/pkg" --identifier com.kalas.inputmethod.TamilTypewriter.pkg --version 0.1.0 \
    --sign "$INSTALLER_ID" "$pkg"
xcrun notarytool submit "$pkg" --keychain-profile "$NOTARY_PROFILE" --wait
xcrun stapler staple "$pkg"
spctl --assess --type install -vv "$pkg"
