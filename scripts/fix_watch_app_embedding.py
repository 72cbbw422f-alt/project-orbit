#!/usr/bin/env python3
"""Correct XcodeGen's legacy watch companion embed phase for Xcode 26+."""
from pathlib import Path
import re

project = Path("VADER.xcodeproj/project.pbxproj")
if not project.is_file():
    raise SystemExit(f"Generated Xcode project not found: {project}")

text = project.read_text(encoding="utf-8")
# Split PBX objects at their headers first. A broad regex spanning arbitrary
# objects can match the same copy phase more than once.
object_pattern = re.compile(
    r"(?ms)^\s*([A-F0-9]{24}) /\* (.*?) \*/ = \{\n"
    r"(.*?)(?=^\s*[A-F0-9]{24} /\* .*? \*/ = \{|\Z)"
)
objects = list(object_pattern.finditer(text))
matches = [
    m for m in objects
    if "Embed Watch Content" in m.group(2)
    and "isa = PBXCopyFilesBuildPhase;" in m.group(3)
    and 'dstPath = "$(CONTENTS_FOLDER_PATH)/Watch";' in m.group(3)
    and "dstSubfolderSpec = 16;" in m.group(3)
]
if len(matches) != 1:
    raise SystemExit(
        "Expected exactly one legacy Embed Watch Content copy phase "
        f"(Watch/ destination, dstSubfolderSpec 16); found {len(matches)}"
    )

m = matches[0]
body = m.group(3)
patched_body = body.replace(
    'dstPath = "$(CONTENTS_FOLDER_PATH)/Watch";', 'dstPath = "";', 1
).replace("dstSubfolderSpec = 16;", "dstSubfolderSpec = 13;", 1)

if 'dstPath = "";' not in patched_body or "dstSubfolderSpec = 13;" not in patched_body:
    raise SystemExit("Patch verification failed")

text = text[:m.start(3)] + patched_body + text[m.end(3):]
project.write_text(text, encoding="utf-8")
print("Patched Embed Watch Content: Watch/ (16) -> PlugIns/ (13)")
