#!/usr/bin/env python3
"""Writes docs/LAYOUT.md and docs/keychart.svg from the layout file."""
import json
import pathlib
from xml.sax.saxutils import escape

root = pathlib.Path(__file__).resolve().parent.parent
layout = json.loads((root / "layout/tamil-old-typewriter.json").read_text(encoding="utf-8"))
keys = layout["keys"]

# Keys that are only a sign after certain letters, such as ^ after ஜ.
combo_signs = {c["key"]: "\u25cc" + c["toSign"] for c in layout["combos"] if c["key"] not in keys and c.get("toSign")}


def legend(ch):
    k = keys.get(ch)
    if not k:
        return combo_signs.get(ch, "")
    if k["type"] in ("prefix", "suffix"):
        return "\u25cc" + k["sign"]
    return k.get("text") or k["base"] + k.get("sign", "")


# On screen order; the file is in scan code order, where ` and \ sit elsewhere.
rows = [("`1234567890-=", '~!@#$%^&*()_+', 0), ("qwertyuiop[]\\", "QWERTYUIOP{}|", 1.5),
        ("asdfghjkl;'", 'ASDFGHJKL:"', 1.8), ("zxcvbnm,./", "ZXCVBNM<>?", 2.3)]
colors = {"base": "#ffffff", "vowel": "#e3f1e5", "prefix": "#fbe3c6", "suffix": "#dfe8fb", "syllable": "#ffffff", "literal": "#eeeeee"}

W, H, G = 74, 78, 6
svg = []
for r, (plain, shift, indent) in enumerate(rows):
    for i, (p, s) in enumerate(zip(plain, shift)):
        x, y = 12 + indent * W * 0.5 + i * (W + G), 12 + r * (H + G)
        fill = colors.get(keys.get(p, {}).get("type"), "#f4f4f4")
        svg.append(f'<rect x="{x}" y="{y}" width="{W}" height="{H}" rx="8" fill="{fill}" stroke="#9a9a9a"/>')
        svg.append(f'<text x="{x+8}" y="{y+17}" class="l">{escape(s)}</text><text x="{x+8}" y="{y+H-9}" class="l">{escape(p)}</text>')
        svg.append(f'<text x="{x+W-9}" y="{y+29}" class="t s">{escape(legend(s))}</text><text x="{x+W-9}" y="{y+H-13}" class="t">{escape(legend(p))}</text>')
width, height = 12 * 2 + 13 * (W + G) + int(1.5 * W * 0.5), 12 * 2 + 4 * (H + G) + 30
note = [("prefix", "typed before the consonant"), ("suffix", "typed after the consonant"), ("vowel", "independent vowel")]
for i, (kind, text) in enumerate(note):
    x, y = 14 + i * 270, height - 34
    svg.append(f'<rect x="{x}" y="{y}" width="18" height="18" rx="3" fill="{colors[kind]}" stroke="#9a9a9a"/><text x="{x+26}" y="{y+14}" class="l">{text}</text>')
(root / "docs/keychart.svg").write_text(
    f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {width} {height}" width="{width}" height="{height}">'
    "<style>.l{font:14px sans-serif;fill:#666}.t{font:25px 'Noto Sans Tamil','Tamil Sangam MN','Nirmala UI',sans-serif;fill:#111;text-anchor:end}.s{font-size:21px;fill:#7a1f2b}</style>"
    f'<rect width="{width}" height="{height}" fill="#fafafa"/>' + "".join(svg) + "</svg>\n", encoding="utf-8")


def code(text):
    text = text.replace("|", "\\|")
    return f"`` {text} ``" if "`" in text else f"`{text}`"


out = ["# Key chart", "", "Generated from `layout/tamil-old-typewriter.json` by `tools/keychart.py`. Do not edit.", "", "![Key chart](keychart.svg)", ""]
for title, kinds in [("Typed before the consonant", ["prefix"]), ("Typed after the consonant", ["suffix"]), ("Consonants", ["base"]),
                     ("Vowels", ["vowel"]), ("Ready-made syllables", ["syllable"]), ("Moved punctuation", ["literal"])]:
    out += [f"## {title}", "", "| Key | Output |", "|---|---|"]
    out += [f"| {code(c)} | {legend(c)} |" for c, k in keys.items() if k["type"] in kinds] + [""]
out += ["## Combinations", "", "| Key | After base | With sign | Becomes | Note |", "|---|---|---|---|---|"]
for c in layout["combos"]:
    becomes = " ".join(filter(None, [c.get("toBase"), c.get("toSign") and "\u25cc" + c["toSign"]]))
    signs = " ".join("\u25cc" + s if s else "none" for s in c["sign"])
    out.append(f"| {code(c['key'])} | {' '.join(c.get('bases', ['any consonant']))} | {signs} | {becomes} | {c.get('note', '').replace('|', chr(92) + '|')} |")
out += ["", "Keys not listed (digits, `.`, `-`, `=`, `(`, `)`, `?`, `!`, `:` and so on) type themselves.", ""]
(root / "docs/LAYOUT.md").write_text("\n".join(out), encoding="utf-8")
