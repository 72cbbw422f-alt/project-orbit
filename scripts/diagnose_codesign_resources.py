#!/usr/bin/env python3
"""Compare sealed CodeResources hashes with the files in a signed Apple bundle."""
from __future__ import annotations

import base64
import hashlib
import plistlib
import sys
from pathlib import Path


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
    resources = bundle / "_CodeSignature" / "CodeResources"
    print(f"RESOURCE_HASH_AUDIT_BUNDLE={bundle}")
    if not resources.is_file():
        print("RESOURCE_HASH_AUDIT_ERROR=CodeResources missing")
        return 2

    try:
        with resources.open("rb") as stream:
            manifest = plistlib.load(stream)
    except Exception as exc:
        print(f"RESOURCE_HASH_AUDIT_ERROR=Cannot parse CodeResources: {exc}")
        return 2

    checked = 0
    mismatches = 0
    missing = 0
    skipped = 0

    # files2 is the modern resource-seal table. "files" is retained for
    # compatibility with older seals and may contain the same paths.
    tables = []
    if isinstance(manifest.get("files2"), dict):
        tables.append(("files2", manifest["files2"]))
    if isinstance(manifest.get("files"), dict):
        tables.append(("files", manifest["files"]))

    seen = set()
    for table_name, entries in tables:
        for relative, metadata in entries.items():
            key = (relative, table_name)
            if key in seen:
                continue
            seen.add(key)
            if not isinstance(metadata, dict):
                expected = decode_hash(metadata)
                algorithm = "sha1"
            elif "hash2" in metadata:
                expected = decode_hash(metadata["hash2"])
                algorithm = "sha256"
            elif "hash" in metadata:
                expected = decode_hash(metadata["hash"])
                algorithm = "sha1"
            else:
                # Nested code seals use cdhash/requirement metadata and must
                # be validated by codesign, not as ordinary file bytes.
                skipped += 1
                continue

            path = bundle / relative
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
                    f"algorithm={algorithm} expected={base64.b64encode(expected).decode()} "
                    f"actual={base64.b64encode(digest).decode()}"
                )

    print(
        f"RESOURCE_HASH_AUDIT_SUMMARY checked={checked} "
        f"mismatches={mismatches} missing={missing} skipped={skipped}"
    )
    return 1 if mismatches or missing else 0


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit("Usage: diagnose_codesign_resources.py BUNDLE.app|BUNDLE.appex")
    raise SystemExit(inspect(Path(sys.argv[1])))
