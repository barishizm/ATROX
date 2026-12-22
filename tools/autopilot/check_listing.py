#!/usr/bin/env python3
"""Limits of the App Store listing draft: lengths, no repeated words, no prices."""
import re, sys
from pathlib import Path
text = (Path(__file__).resolve().parents[2] / "docs/APP-STORE-LISTING.md").read_text(encoding="utf-8")
LIMITS = {"Name": 30, "Subtitle": 30, "Keywords": 100, "Promotional text": 170, "Ad": 30, "Alt başlık": 30, "Anahtar kelimeler": 100, "Tanıtım metni": 170}
problems, values = [], {}
for label, limit in LIMITS.items():
    m = re.search(rf"^\*\*{label}:\*\* (.+)$", text, re.M)
    if not m: problems.append(f"{label} is missing"); continue
    values[label] = m.group(1); print(f"{label}: {len(m.group(1))}/{limit}")
    if len(m.group(1)) > limit: problems.append(f"{label} is {len(m.group(1))} of {limit}")
for name, sub, keys in (("Name", "Subtitle", "Keywords"), ("Ad", "Alt başlık", "Anahtar kelimeler")):
    used = set(re.findall(r"\w+", (values.get(name, "") + " " + values.get(sub, "")).lower()))
    words = values.get(keys, "").lower().split(",")
    for w in words:
        if w in used: problems.append(f"{keys}: '{w}' is already in the name or subtitle")
        if w != w.strip(): problems.append(f"{keys}: space around '{w}'")
    if len(set(words)) != len(words): problems.append(f"{keys}: a word twice")
if re.search(r"[$€₺]\s?\d|\d\s?(TL|USD|EUR)", text): problems.append("a price in the text")
print("\n".join(problems) or "ok"); sys.exit(bool(problems))
