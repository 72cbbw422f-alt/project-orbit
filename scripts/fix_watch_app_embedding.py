#!/usr/bin/env python3
"""Correct XcodeGen's legacy watch companion embed phase for Xcode 26+."""
from pathlib import Path
import re

project = Path("VADER.xcodeproj/project.pbxproj")
if not project.is_file():
    raise SystemExit(f"Generated Xcode project not found: {project}")

text = project.read_text(encoding="utf-8")
pattern = re.compile(
    r"(?ms)^\s*[A-F0-9]{24} /\* .*?\*/ = \{\n"
    r".*?isa = PBXCopyFilesBuildPhase;.*?^\s*\};"
)
matches = [
    m for m in pattern.finditer(text)
    if 'dstPath = "$(CONTENTS_FOLDER_PATH)/Watch";' in m.group(0)
    and "dstSubfolderSpec = 16;" in m.group(0)
]
if len(matches) != 1:
    raise SystemExit(
        "Expected exactly one legacy Embed Watch Content phase "
        f"(Watch/ destination, dstSubfolderSpec 16); found {len(matches)}"
    )

m = matches[0]
block = m.group(0)
if "Embed Watch Content" not in block:
    raise SystemExit("Matched legacy phase is not named Embed Watch Content; refusing patch")

patched = block.replace(
    'dstPath = "$(CONTENTS_FOLDER_PATH)/Watch";', 'dstPath = "";', 1
).replace("dstSubfolderSpec = 16;", "dstSubfolderSpec = 13;", 1)

if 'dstPath = "";' not in patched or "dstSubfolderSpec = 13;" not in patched:
    raise SystemExit("Patch verification failed")

text = text[:m.start()] + patched + text[m.end():]
project.write_text(text, encoding="utf-8")
print("Patched Embed Watch Content: Watch/ (16) -> PlugIns/ (13)")
