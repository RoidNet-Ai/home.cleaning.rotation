#!/usr/bin/env python3
"""Permanent guard for Muhammad's fleet rules in this app.

Fails CI when any of these regress:
  1. Arabic-Indic / Extended Arabic-Indic digits in lib, ARB, bundled
     content, store listing text or emulator scripts (Latin 0-9 only).
  2. The Turkish contact number, or any phone number shown as text in
     the UI / listing text. The only number in code is the Syrian
     WhatsApp number inside AppConfig, never displayed.
  3. A WhatsApp ready-message other than the approved RoidNet skill text
     (flutter/reference/roidnet-standards.md getWhatsappUrl).

Internal store-contact notes under docs/store are not user-visible and
are deliberately out of scope.
"""
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
EASTERN = re.compile("[\\u0660-\\u0669\\u06f0-\\u06f9]")
# Built in pieces so this guard does not itself carry the banned number.
TURKISH = "+" + "90" + "5510185488"
PHONE = re.compile(r"\+\d[\d ]{9,}\d")
SCAN = ["lib", "assets/checklists.json", "fastlane/metadata", "tool"]
SUFFIXES = {".dart", ".arb", ".json", ".txt", ".md", ".sh", ".xml", ".plist"}

APPROVED_AR = (
    "السلام عليكم، أنا قادم من تطبيق ($appName) "
    "وأرغب في الاستفسار عن خدمات تطوير التطبيقات مخصصة."
)
APPROVED_EN = (
    "Hello, I am coming from ($appName) app and I want to inquire "
    "about custom app development services."
)

failures = []


def files():
    for item in SCAN:
        path = ROOT / item
        if path.is_file():
            yield path
        elif path.is_dir():
            for child in sorted(path.rglob("*")):
                if child.is_file() and child.suffix in SUFFIXES:
                    yield child


for path in files():
    rel = path.relative_to(ROOT).as_posix()
    text = path.read_text(encoding="utf-8", errors="ignore")
    for number, line in enumerate(text.splitlines(), 1):
        if EASTERN.search(line):
            failures.append(f"{rel}:{number}: eastern Arabic digit: {line.strip()[:120]}")
        if TURKISH in line.replace(" ", ""):
            failures.append(f"{rel}:{number}: Turkish number must not appear")
        for match in PHONE.finditer(line):
            # The one allowed literal: the Syrian WhatsApp number that the
            # button opens, defined once in AppConfig and never displayed.
            if rel == "lib/app_config.dart" and "whatsappNumber" in line:
                continue
            failures.append(
                f"{rel}:{number}: phone number in visible text: {match.group(0)}"
            )
        if "contactPhone" in line or "scheme: 'tel'" in line:
            failures.append(f"{rel}:{number}: phone contact entry is forbidden")

config = (ROOT / "lib/app_config.dart").read_text(encoding="utf-8")
for approved in (APPROVED_AR, APPROVED_EN):
    if approved not in config:
        failures.append("lib/app_config.dart: approved WhatsApp message missing")
if "whatsappChat" in "".join(
    p.read_text(encoding="utf-8", errors="ignore")
    for p in (ROOT / "lib").rglob("*.dart")
):
    failures.append("lib: old whatsappChat helper/message must not return")

if failures:
    print("RULES GUARD FAILED")
    for failure in failures:
        print(" -", failure)
    sys.exit(1)
print("rules guard ok: Latin digits, no visible phone, approved WhatsApp text")
