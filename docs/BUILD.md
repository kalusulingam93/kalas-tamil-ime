# Build, sign, register

All commands start in the repository root unless noted. Install Rust from
<https://rustup.rs> first, then run `cargo test --workspace`.

## Windows

**Needs** Visual Studio 2022 with "Desktop development with C++", CMake, and
Inno Setup 6 for the installer.

```powershell
platforms\windows\scripts\build.ps1            # x64 and x86 DLLs into platforms\windows\dist
platforms\windows\scripts\install-dev.ps1      # elevated; -Uninstall removes it
```

Then press Win+Space. Both DLLs are required: a 32-bit program such as 32-bit Office
can only load the x86 one.

**Registration.** `regsvr32` runs `DllRegisterServer` in each DLL, which writes

| What | Where or how |
|---|---|
| COM class | `HKLM\SOFTWARE\Classes\CLSID\{E3BC993D-804F-4F9D-8D4A-8B350F5494DF}\InprocServer32`, `ThreadingModel=Apartment` |
| Profile | `ITfInputProcessorProfileMgr::RegisterProfile`, language 0x0449 (ta-IN), profile `{06FA42D2-CAE5-4A9A-8DF1-AB0B7B9D26B8}` |
| Categories | `TIP_KEYBOARD`, `TIPCAP_IMMERSIVESUPPORT` (Start search, Store apps), `TIPCAP_SYSTRAYSUPPORT` (input switcher), `TIPCAP_UIELEMENTENABLED` |

Registration is per machine. Adding the keyboard to a user's list is a separate step:
the setup program calls `InstallLayoutOrTip`, the developer script uses
`Set-WinUserLanguageList`. Other accounts add it in Settings > Time & language >
Language & region > Tamil > Keyboards.

**Signing.** Microsoft requires third-party IMEs to be signed, and Windows can block
or remove unsigned ones. Sign both DLLs, compile the installer, sign that too:

```powershell
$files = 'platforms\windows\dist\x64\KalasTamilTypewriter.dll', 'platforms\windows\dist\x86\KalasTamilTypewriter.dll'
signtool sign /fd SHA256 /tr http://timestamp.digicert.com /td SHA256 /n "CERTIFICATE NAME" $files
iscc platforms\windows\installer\setup.iss
signtool sign /fd SHA256 /tr http://timestamp.digicert.com /td SHA256 /n "CERTIFICATE NAME" "platforms\windows\dist\Kalas_Tamil (OT).exe"
signtool verify /pa /v "platforms\windows\dist\Kalas_Tamil (OT).exe"
```

From India, use an OV certificate from a certificate authority. Microsoft's cheaper
Artifact Signing service is limited to organizations in the USA, Canada, EU and UK and
individuals in the USA and Canada. An EV certificate no longer avoids SmartScreen
warnings, so it is not worth the extra cost.
See <https://learn.microsoft.com/windows/apps/package-and-deploy/code-signing-options>.

**Permissions.** Administrator rights to install, none to use. Keep the files under
Program Files: app containers can read that folder, and Start search runs in one.

**Not supported yet:** Windows on Arm. Native Arm64 apps cannot load an x64 DLL, so
it needs an Arm64X build. The installer refuses to run there.

## macOS

**Needs** Xcode command line tools and macOS 12 or later.

```bash
rustup target add aarch64-apple-darwin x86_64-apple-darwin
platforms/macos/scripts/build.sh          # for this Mac, ad hoc signature
platforms/macos/scripts/install-dev.sh    # into ~/Library/Input Methods, then registers
```

For Intel and Apple silicon in one app, use `ARCHS="arm64 x86_64"`. Recent Apple tools can
lack the Intel Swift libraries; the link then fails on `swiftCompatibility56`. Build with an
older Xcode, or ship `ARCHS=arm64` only.

Sign out and in after the very first install. If the entry is missing: System Settings
> Keyboard > Text Input > Edit > + > Tamil > Kalas_Tamil (OT). Switch with the
globe key or Control+Space.

**Registration.** The bundle must be in `~/Library/Input Methods` or
`/Library/Input Methods`, and its identifier must contain `.inputmethod.`. The app's
`--register` option calls `TISRegisterInputSource` and `TISEnableInputSource`.

**Permissions: none.** An InputMethodKit input source does *not* need Accessibility or
Input Monitoring. Those are for programs that hook the keyboard from outside. If you
are ever tempted to ask for them, something is wrong. macOS itself switches third-party
input methods off in password fields.

**Signing and notarizing**, with an Apple Developer Program membership:

```bash
xcrun notarytool store-credentials kalas     # once
SIGN_ID="Developer ID Application: NAME (TEAMID)" \
INSTALLER_ID="Developer ID Installer: NAME (TEAMID)" \
NOTARY_PROFILE=kalas platforms/macos/scripts/package.sh
```

This produces a signed, stapled `.pkg` that installs for all users.

For a disk image to drag from instead, run `build.sh` and then `make-dmg.sh` with the same
`SIGN_ID` and `NOTARY_PROFILE`. Without them the image works only on your own Mac; elsewhere
Gatekeeper blocks it.

## Android

**Needs** JDK 17 or later, Android SDK 36, NDK 28.2.13676358, Gradle 8.13 or later.

```bash
cargo install cargo-ndk
rustup target add aarch64-linux-android armv7-linux-androideabi x86_64-linux-android i686-linux-android
cd platforms/android
gradle wrapper --gradle-version 8.14.3       # once; commit the result
./gradlew test installDebug
```

Open **Kalas_Tamil (OT)** on the phone and follow the two buttons, or:

```bash
adb shell ime enable com.kalas.tamiltypewriter/.KalasTamilIme
adb shell ime set com.kalas.tamiltypewriter/.KalasTamilIme
```

**Manifest.** The service holds `android.permission.BIND_INPUT_METHOD`, so only the system
can bind to it, answers `android.view.InputMethod`, and points to `res/xml/method.xml`.
The app requests no permissions, not even internet. Android still shows its standard
warning that a keyboard can collect what you type.

**Hardware keyboards.** Keys are read by position, so leave the physical layout on
English (US). Digits and symbols the Tamil layout does not use still follow the physical
layout. The touch keyboard stays hidden unless "Show on-screen keyboard" is on.

**Release.** Create a key once and keep a backup; Play updates depend on it.

```bash
keytool -genkeypair -v -keystore kalas-release.jks -alias kalas -keyalg RSA -keysize 4096 -validity 10000
```

Put `kalasKeystore`, `kalasKeystorePassword`, `kalasKeyAlias` and `kalasKeyPassword` in
`~/.gradle/gradle.properties`, then `./gradlew bundleRelease`. Google Play has required
target API 36 since 31 August 2026, which is what this project sets. For APKs shared outside
Play, register for Android developer verification, which Google is extending worldwide
in 2027: <https://developer.android.com/developer-verification>.

## iPad and iPhone

**Needs** a Mac with Xcode (the full app, not only the command line tools) and Rust. iPadOS 15
or later.

1. Open `platforms/ios/KalasTamil.xcodeproj`.
2. In the project settings, choose your team under Signing & Capabilities for **both** targets,
   `KalasTamil` and `KalasKeyboard`. If the identifier is taken, change `com.kalas` in both; the
   keyboard's must stay the app's plus `.keyboard`.
3. Connect the iPad, choose it as the destination and press Run. The first time, turn on
   Settings > Privacy & Security > Developer Mode on the iPad, and trust the developer under
   Settings > General > VPN & Device Management.
4. Follow the three steps in the app.

With a free Apple Account the app stops after 7 days and must be installed again. With the paid
Apple Developer Program, use TestFlight (90 days per build) or register the devices (a year).

iPadOS does not pass a hardware keyboard's keys to third-party keyboards, so the
keyboard itself works by touch only. The app has a writing page (`App/WritingView.swift`) where a
hardware keyboard types this layout; copy the text from there into other apps. The simulator tests are `platforms/ios/scripts/test-simulator.sh`.
