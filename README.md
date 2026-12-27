# Kalas_Tamil (OT)

A native Tamil input method for Windows, macOS and Android with one layout: the
Tamil Old Typewriter, with the pulli typed before its letter. It outputs plain Unicode and never sets a font.

Author: Kalusulingam Pitchaikani, connect.kalas@gmail.com

![Key chart](docs/keychart.svg)

## Status

| Part | State |
|---|---|
| Engine and layout | Built and tested on Linux: `cargo test --workspace` |
| Android JNI bridge | Built and tested on a desktop JVM |
| iPad app | Built with Xcode 26 and typed on in a simulated iPad (9th generation), see `.github/workflows/ios.yml`. **Not yet on a real iPad; moving the cursor in the middle of a syllable is not verified** |
| Android app | Built with the Android SDK and typed on by touch and by key events on an Android 14 emulator, see `.github/workflows/android.yml`. **Not yet tried on a real phone or with a real Bluetooth keyboard** |
| Windows adapter | Built with MSVC, installed, typed into with real key events and uninstalled on Windows Server 2022 by `.github/workflows/windows.yml`. **Not yet tried in Word or Excel; not signed** |
| macOS adapter | Built, installed and in use on an Apple silicon Mac. **Word, Excel and KalasWrite not yet confirmed; Intel not built** |

Work through [docs/TEST-MATRIX.md](docs/TEST-MATRIX.md) before giving it to anyone.

## Where things are

```
layout/tamil-old-typewriter.json   every key, combination and touch row; no table exists in code
core/engine                        the state machine (Rust, no platform code)
core/ffi                           C interface for Windows and macOS
core/jni                           Java interface for Android
platforms/windows                  Text Services Framework DLL, C++
platforms/macos                    InputMethodKit app, Swift
platforms/android                  InputMethodService app, Kotlin
platforms/ios                      iPad and iPhone keyboard extension, Swift
docs/BUILD.md                      build, signing, registration, permissions
docs/LAYOUT.md                     key chart, generated from the layout file
docs/TEST-MATRIX.md                manual tests per application
```

## How it works

Only the syllable being typed is held back, as composing text. The adapters show
it with the system's own composition mechanism, which is what keeps formula bars,
undo and autosave consistent. For every key the engine returns three things:

1. `commit`: finished text to insert
2. `preedit`: composing text to show, possibly empty
3. `consumed`: if false, the application should handle the key as well

| Keys | On screen | Why |
|---|---|---|
| `b` | ெ | Prefix sign, waiting. Never committed on its own. Any other waiting sign (pulli, ி ீ ு ூ) is not shown at all |
| `b f` | கெ | Reordered: the consonant is stored first |
| `b f h` | கொ | One code point, U+0BCA, so the text is always NFC |
| Backspace | கெ | Undoes one keystroke |
| Backspace | ெ | |
| Backspace | | Composition ends; the next Backspace belongs to the application |

Some keys can only be understood from what follows. `b t s` shows வௌ, but `h` next
turns it into வெளா. `h` is ா after a consonant and ர where ா is impossible, so `p h`
gives ரி. These rules are the `asBase` and `splitOn` entries in the layout file.

A sign with nothing to sit on is refused when the application lets the IME read the
text before the cursor. Where it does not, `policy.unknownContext` decides:
`accept` (the default) lets you repair text you have just backspaced into, `reject`
never risks a loose mark.

## Changing the layout

Edit the JSON, then:

```
cargo test --workspace
cargo run --example type -p kalas-tamil-engine -- 'jpk;H'
python3 tools/keychart.py
```

The file is validated when loaded: signs must be single precomposed characters and
unknown fields are errors. If it cannot be loaded, keys pass through as English.

## Decisions to confirm

- **The letters** agree with two published Tamil typewriter charts. This is not Bamini:
  ெ is `b`, ே is `n`, டி is `o`, ழ is `H`.
- **ி ீ ு ூ come before the letter**, like the pulli: `p u` is ரி, `[ g` is பு. ா (`h`) comes
  after, and so does `^` ூ on the grantha letters: `$ ^` is ஜூ.
- **ூ**: `:` before `L K U G` gives டூ மூ ரூ ழூ; elsewhere `:` is a colon. `}` after a ு form
  works for every letter: `J }` is தூ.
- **Punctuation** differs between published charts. Here `.` types a comma, `/` a full stop,
  `>` a question mark, `|` an exclamation mark and `@` a double quote. `A` types ₹ and `B` types @. The numeric keypad
  always types plain characters, which matters for decimals in spreadsheets.
- **`=` types `=`**, so a cell can start a formula. ஸ்ரீ is `_`.

## Built apps

| For | File |
|---|---|
| Android | `app/Kalas_Tamil-Android.apk` |
| Windows | `app/Kalas_Tamil-Windows-Setup.exe` (not signed) |
| Mac with an Apple chip | `app/Kalas_Tamil-Mac-AppleSilicon.dmg` |
| iPad | `app/Kalas_Tamil-iPad-unsigned.ipa` (must be signed before it installs) |
