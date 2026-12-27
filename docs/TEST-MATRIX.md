# Test matrix

The table below is still empty. The engine behaviour behind each case is covered by
`cargo test`; this checks what only a real application can show.

## Cases

Switch to the IME, type the keys exactly, and compare. ⌫ is Backspace, ␣ is Space.

| # | Do this | Expect |
|---|---|---|
| T1 | `jpk;H␣` | தமிழ், nothing underlined after the space |
| T2 | `bfh nfh bfs` | கொ கோ கௌ |
| T3 | `bt;ss;k btps xps` | வெள்ளம் வெளி ஒளி |
| T4 | `fhpuU;s` | காரிருள் |
| T5 | `b` ⌫ `;` ⌫ `p` ⌫ `f` | க, with no ெ, pulli or ி left anywhere |
| T6 | `bfh` ⌫⌫⌫ | கெ, then ெ, then empty. Text before it is untouched |
| T7 | `b`, then click elsewhere | The ெ disappears |
| T8 | `bf`, then click elsewhere | கெ stays, once, and the cursor stays where you clicked |
| T9 | `bf`, then Enter or Tab | கெ is entered and the application moves on, with one key press |
| T10 | `bf`, then Ctrl+S or Cmd+S | Saved text includes கெ |
| T11 | Select a word, type `f` | The word is replaced by க |
| T12 | Type `jpk;H`, then Undo | Sensible steps; no stray marks |
| T13 | Change the font of T1-T4 to Noto Sans Tamil, Nirmala UI, Latha, InaiMathi, TAU-Paalai | Same text, no boxes or dotted circles |
| T14 | Switch to English with the system shortcut mid-word (`bf`) | கெ is kept; English types normally |
| T15 | Type 30 seconds at full speed | No lost, doubled or reordered letters |

Spreadsheets only:

| # | Do this | Expect |
|---|---|---|
| S1 | Select an empty cell, type `bkh;jj;k`, Enter | மொத்தம், including the first letter |
| S2 | The same in the formula bar | Same, and cell and bar agree throughout |
| S3 | F2 on a filled cell, ⌫, retype | Edited in place |
| S4 | `=`, then switch to English, `LEN(A1)`, Enter, with மொத்தம் in A1 | 7 (code points: ம ொ த ் த ம ்) |
| S5 | Filter or Find for மொத்தம் typed with the IME | Finds S1, and text from another Unicode Tamil keyboard |
| S6 | `bf`, then Escape | The edit is cancelled as usual |

## Results

Write P, F with a note, or - where it does not apply.

| Application | T1 | T2 | T3 | T4 | T5 | T6 | T7 | T8 | T9 | T10 | T11 | T12 | T13 | T14 | T15 | S1 | S2 | S3 | S4 | S5 | S6 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Windows: Word | | | | | | | | | | | | | | | | - | - | - | - | - | - |
| Windows: Excel | | | | | | | | | | | | | | | | | | | | | |
| Windows: LibreOffice Calc | | | | | | | | | | | | | | | | | | | | | |
| Windows: KalasWrite | | | | | | | | | | | | | | | | - | - | - | - | - | - |
| Windows: KalasCalc | | | | | | | | | | | | | | | | | | | | | |
| Windows: Chrome or Edge | | | | | | | | | | | | | | | | - | - | - | - | - | - |
| Windows: Firefox | | | | | | | | | | | | | | | | - | - | - | - | - | - |
| Windows: Start search | | | | | | | | | | | | | | | | - | - | - | - | - | - |
| Windows: Save As dialog | | | | | | | | | | | | | | | | - | - | - | - | - | - |
| Windows: Notepad | | | | | | | | | | | | | | | | - | - | - | - | - | - |
| macOS: Word | | | | | | | | | | | | | | | | - | - | - | - | - | - |
| macOS: Excel | | | | | | | | | | | | | | | | | | | | | |
| macOS: LibreOffice Calc | | | | | | | | | | | | | | | | | | | | | |
| macOS: KalasWrite | | | | | | | | | | | | | | | | - | - | - | - | - | - |
| macOS: KalasCalc | | | | | | | | | | | | | | | | | | | | | |
| macOS: Safari | | | | | | | | | | | | | | | | - | - | - | - | - | - |
| macOS: Chrome | | | | | | | | | | | | | | | | - | - | - | - | - | - |
| macOS: Spotlight | | | | | | | | | | | | | | | | - | - | - | - | - | - |
| macOS: Save dialog | | | | | | | | | | | | | | | | - | - | - | - | - | - |
| macOS: TextEdit | | | | | | | | | | | | | | | | - | - | - | - | - | - |
| Android: Word | | | | | | | | | | | | | | | | - | - | - | - | - | - |
| Android: Excel | | | | | | | | | | | | | | | | | | | | | |
| Android: KalasWrite | | | | | | | | | | | | | | | | - | - | - | - | - | - |
| Android: KalasCalc | | | | | | | | | | | | | | | | | | | | | |
| Android: Chrome | | | | | | | | | | | | | | | | - | - | - | - | - | - |
| Android: system search | | | | | | | | | | | | | | | | - | - | - | - | - | - |
| Android: WhatsApp | | | | | | | | | | | | | | | | - | - | - | - | - | - |

## Also check

- **Windows:** the same tests in 32-bit and 64-bit Office; Win+Space, Alt+Shift and the taskbar
  switcher; a program running as administrator; password boxes; Remote Desktop.
- **macOS:** globe key, Control+Space; Intel and Apple silicon; after sleep and wake; password fields.
- **Android:** touch and Bluetooth keyboards, both orientations; Ctrl+Space or Meta+Space; a password
  field (key caps turn to English); long-press Backspace; TalkBack.

## KalasWrite and KalasCalc

These must support composing text like any other application. If they are built on the native
text controls, Qt, Electron or Flutter, that comes with the toolkit. If they draw their own
editor, they have to implement it: TSF or IMM32 messages on Windows, `NSTextInputClient` on
macOS, `InputConnection` on Android. A sign that it is missing: T1 works but T5-T8 fail.
Implementing "text before the cursor" as well lets the IME refuse loose signs.
