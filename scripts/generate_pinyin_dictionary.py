#!/usr/bin/env python3
"""Generate a compact Swift pinyin dictionary from Rime's pinyin_simp schema.

The generated source is vendored into InputCore so the keyboard never needs
network access at runtime. The upstream dictionary is Apache-2.0 licensed;
its license notice is reproduced in the generated Swift file header.
"""

from __future__ import annotations

from collections import defaultdict
from pathlib import Path
import re
import unicodedata
import urllib.request

ROOT = Path(__file__).resolve().parent.parent
SOURCE_URL = (
    "https://cdn.jsdelivr.net/gh/rime/rime-pinyin-simp@master/"
    "pinyin_simp.dict.yaml"
)
LICENSE_URL = (
    "https://cdn.jsdelivr.net/gh/rime/rime-pinyin-simp@master/LICENSE"
)
CACHE_DIR = ROOT / ".build" / "pinyin-source"
DICTIONARY_CACHE = CACHE_DIR / "pinyin_simp.dict.yaml"
LICENSE_CACHE = CACHE_DIR / "LICENSE.rime-pinyin-simp"
OUTPUT = ROOT / "Sources" / "InputCore" / "Pinyin" / "PinyinDictionaryData.swift"

TONE_MARK_TO_V = {
    "ǖ": "v",
    "ǘ": "v",
    "ǚ": "v",
    "ǜ": "v",
    "ü": "v",
    "Ü": "v",
}


def fetch(url: str, destination: Path) -> str:
    if destination.exists():
        return destination.read_text(encoding="utf-8")
    destination.parent.mkdir(parents=True, exist_ok=True)
    with urllib.request.urlopen(url, timeout=60) as response:
        data = response.read()
    destination.write_bytes(data)
    return data.decode("utf-8")


def normalize_pinyin(value: str) -> str:
    value = "".join(TONE_MARK_TO_V.get(char, char) for char in value)
    value = unicodedata.normalize("NFKD", value)
    value = "".join(char for char in value if not unicodedata.combining(char))
    value = value.lower().replace("u:", "v")
    return re.sub(r"[^a-z]", "", value)


def parse_entries(text: str) -> tuple[dict[str, dict[str, int]], set[str]]:
    entries: dict[str, dict[str, int]] = defaultdict(dict)
    syllables: set[str] = set()
    for line in text.splitlines():
        if not line or line[0] in "#.-" or line.startswith(("name:", "version:", "sort:", "...")):
            continue
        parts = line.split("\t")
        if len(parts) < 3:
            continue
        word, pinyin, raw_weight = parts[0], parts[1], parts[2]
        key = normalize_pinyin(pinyin)
        if not key or not word:
            continue
        if len(pinyin.split()) == 1:
            syllables.add(key)
        try:
            weight = int(raw_weight)
        except ValueError:
            weight = 0
        if any(separator in word for separator in (",", ":", "|", "\t", "\n")):
            continue
        if word not in entries[key] or weight > entries[key][word]:
            entries[key][word] = weight
    return entries, syllables


def render_swift(
    entries: dict[str, dict[str, int]], syllables: set[str], license_text: str
) -> str:
    license_lines = "\n".join(
        "// " + line if line else "//" for line in license_text.rstrip().splitlines()
    )
    payload_lines = []
    for key in sorted(entries):
        candidates = sorted(entries[key].items(), key=lambda item: (-item[1], item[0]))
        rendered = ",".join(f"{word}:{weight}" for word, weight in candidates)
        payload_lines.append(f"{key}\t{rendered}")
    payload = "\n".join(payload_lines)
    ordered_syllables = sorted(syllables)
    syllable_lines = [
        " ".join(ordered_syllables[index : index + 16])
        for index in range(0, len(ordered_syllables), 16)
    ]
    syllable_payload = "\n".join(syllable_lines)
    return f'''// Generated file. Do not edit manually.
// Source: https://github.com/rime/rime-pinyin-simp
// Data: pinyin_simp.dict.yaml (derived from Android Open Source Project PinyinIME)
// Regenerate with: python3 scripts/generate_pinyin_dictionary.py
//
// Upstream license notice:
{license_lines}
//
// Summary: {len(entries)} pinyin keys, {len(syllables)} syllables, {sum(len(v) for v in entries.values())} candidates.

enum PinyinDictionaryData {{
    static let payload: String = """
{payload}
"""

    static let syllablePayload: String = """
{syllable_payload}
"""

    static let syllables: Set<String> = Set(
        syllablePayload.split(whereSeparator: {{ $0 == " " || $0 == "\\n" }}).map(String.init)
    )
}}
'''


def main() -> None:
    dictionary_text = fetch(SOURCE_URL, DICTIONARY_CACHE)
    license_text = fetch(LICENSE_URL, LICENSE_CACHE)
    entries, syllables = parse_entries(dictionary_text)
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    OUTPUT.write_text(render_swift(entries, syllables, license_text), encoding="utf-8")
    print(f"Generated {OUTPUT.relative_to(ROOT)} with {len(entries)} pinyin keys")


if __name__ == "__main__":
    main()
