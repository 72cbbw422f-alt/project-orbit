#!/usr/bin/env python3
"""Audit ordinary sealed resources without misclassifying signed executables."""
from __future__ import annotations

import base64
import hashlib
import plistlib
import sys
from pathlib import Path, PurePosixPath


def decode_hash(value):
    if isinstance(value, bytes):
        return value
    if isinstance(value, str):
        try:
            return base64.b64decode(value, validate=True)
        except Exception:
            return value.encode("utf-8")
    return None


def inspect(bundle: Path) -> int:
    bundle = bundle.resolve()
    resources = bundle / "_CodeSignature" / "CodeResources"
    print(f"RESOURCE_HASH_AUDIT_BUNDLE={bundle}")
    if not resources.is_file():
        print("RESOURCE_HASH_AUDIT_ERROR=CodeResources missing")
        return 2

    try:
        with resources.open("rb") as stream:
            manifest = plistlib.load(stream)
        with (bundle / "Info.plist").open("rb") as stream:
            info = plistlib.load(stream)
    except Exception as exc:
        print(f"RESOURCE_HASH_AUDIT_ERROR=Cannot parse bundle metadata: {exc}")
        return 2

    executable = info.get("CFBundleExecutable")
    print(f"RESOURCE_HASH_AUDIT_EXECUTABLE={executable!r}")
    tables = []
    for name in ("files2", "files"):
        value = manifest.get(name)
        if isinstance(value, dict):
            tables.append((name, value))
    if not tables:
        print("RESOURCE_HASH_AUDIT_ERROR=No files/files2 resource table found")
        return 2

    checked = mismatches = missing = skipped = unsafe = 0
    for table_name, entries in tables:
        print(f"RESOURCE_HASH_TABLE={table_name} entries={len(entries)}")
        for relative, metadata in entries.items():
            relative_path = PurePosixPath(relative)
            if relative_path.is_absolute() or ".." in relative_path.parts:
                unsafe += 1
                print(f"UNSAFE_RESOURCE_PATH [{table_name}] {relative}")
                continue

            # Apple's executable seal is a code-signing special case, not a
            # raw file digest. Let codesign verify it; do not compare bytes.
            if relative == executable:
                skipped += 1
                print(f"SKIP_EXECUTABLE_CODESIGN_SPECIAL_CASE [{table_name}] {relative}")
                continue

            if isinstance(metadata, dict):
                if "hash2" in metadata:
                    expected, algorithm = decode_hash(metadata["hash2"]), "sha256"
                elif "hash" in metadata:
                    expected, algorithm = decode_hash(metadata["hash"]), "sha1"
                else:
                    skipped += 1
                    print(f"SKIP_NESTED_CODE_SEAL [{table_name}] {relative}")
                    continue
            else:
                expected, algorithm = decode_hash(metadata), "sha1"

            path = bundle.joinpath(*relative_path.parts)
            if path.is_symlink():
                skipped += 1
                print(f"SKIP_SYMLINK_CODESIGN_SPECIAL_CASE [{table_name}] {relative}")
                continue
            if not path.is_file():
                missing += 1
                print(f"MISSING [{table_name}] {relative}")
                continue
            if expected is None:
                skipped += 1
                print(f"SKIP_UNDECODABLE_HASH [{table_name}] {relative}")
                continue

            digest = hashlib.new(algorithm, path.read_bytes()).digest()
            checked += 1
            if digest != expected:
                mismatches += 1
                print(
                    f"HASH_MISMATCH [{table_name}] {relative} "
                    f"algorithm={algorithm} "
                    f"expected={base64.b64encode(expected).decode()} "
                    f"actual={base64.b64encode(digest).decode()}"
                )

    print(
        f"RESOURCE_HASH_AUDIT_SUMMARY checked={checked} "
        f"mismatches={mismatches} missing={missing} "
        f"skipped={skipped} unsafe_paths={unsafe}"
    )
    return 1 if mismatches or missing or unsafe else 0


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit("Usage: diagnose_codesign_resources.py BUNDLE.app|BUNDLE.appex")
    raise SystemExit(inspect(Path(sys.argv[1])))
