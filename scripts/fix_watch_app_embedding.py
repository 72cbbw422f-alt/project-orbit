#!/usr/bin/env python3
"""Patch XcodeGen's legacy Watch/ embed destination for Xcode 26+.

XcodeGen currently emits an Embed Watch Content copy phase targeting
$(CONTENTS_FOLDER_PATH)/Watch (dstSubfolderSpec 16). For current Xcode
toolchains the companion watchOS app must be embedded in PlugIns instead.
"""
from pathlib import Path
import re
import sys

project = Path("VADER.xcodeproj/project.pbxproj")
if not project.is_file():
    raise SystemExit(f"Generated Xcode project not found: {project}")

text = project.read_text(encoding="utf-8")
blocks = list(re.finditer(
    r"(?ms)^\s*[A-F0-9]{24} /\* .*?\*/ = \{\n.*?isa = PBXCopyFilesBuildPhase;.*?^\s*\};",
    text,
))
matches = []
for match in blocks:
    block = match.group(0)
    if 'dstPath = "$(CONTENTS_FOLDER_PATH)/Watch";' in block and "dstSubfolderSpec = 16;" in block:
        matches.append(match)

if len(matches) != 1:
    raise SystemExit(
        "Expected exactly one legacy Watch embed copy phase "
        f"(dstPath=$(CONTENTS_FOLDER_PATH)/Watch, dstSubfolderSpec=16), found {len(matches)}. "
        "Refusing to modify an ambiguous Xcode project."
    )

match = matches[0]
block = match.group(0)
block = block.replace('dstPath = "$(CONTENTS_FOLDER_PATH)/Watch";', 'dstPath = "";', 1)
block = block.replace("dstSubfolderSpec = 16;", "dstSubfolderSpec = 13;", 1)
text = text[:match.start()] + block + text[match.end():]

if 'dstPath = "";' not in block or "dstSubfolderSpec = 13;" not in block:
    raise SystemExit("Watch embed destination patch verification failed")

project.write_text(text, encoding="utf-8")
print("Patched Watch companion embedding: Watch/ (16) -> PlugIns/ (13)")
