#!/usr/bin/env python3
"""Populate the Gradle module cache with the jars the L3 host generator needs.

maplesu_l3.ko is not a plain C build. tools/specgen/specgen/product.py compiles and
runs the manager's own Kotlin generator on the host JVM to read the subject layout
out of the kernel Image, and it finds the Kotlin toolchain through

    $GRADLE_USER_HOME/caches/modules-2/files-2.1/<group>/<artifact>/<version>/*/*.jar

On a developer machine Gradle has already resolved those. A CI runner that only
builds a kernel module has never run Gradle, so the cache is empty and product.py
raises ULTRA_HOST_DEPENDENCY_MISSING. This script fetches exactly the seven artifacts
product.py asks for - and nothing else - into that layout.

Every download is verified by SHA-256 against a value pinned below. An artifact that
does not match is rejected rather than cached: the generator must never run against a
jar this script cannot vouch for.

Versions are the ones hard-coded in product.py, which match gradle/libs.versions.toml.
If either moves, this table has to move with it - and the digests catch the half that
was forgotten.

Usage: python tools/provision_host_deps.py [--check]
  --check  report what is present without downloading anything
"""
from __future__ import annotations

import hashlib
import os
from pathlib import Path
import sys
import urllib.request

CENTRAL = "https://repo1.maven.org/maven2"

# (group, artifact, version, sha256 of the .jar exactly as published)
ARTIFACTS = [
    ("org.jetbrains.kotlin", "kotlin-stdlib", "2.4.20",
     "2226de463d309d4a5500a481320b3dea515a6981dcae1def531fbc158884e25f"),
    ("org.jetbrains", "annotations", "13.0",
     "ace2a10dc8e2d5fd34925ecac03e4988b2c0f851650c94b8cef49ba1bd111478"),
    ("org.jetbrains.kotlinx", "kotlinx-serialization-json-jvm", "1.11.0",
     "563a25b4eb5c9128ae9c2479f3d1a5c44dcd176112b91cf03682e906eba5c935"),
    ("org.jetbrains.kotlinx", "kotlinx-serialization-core-jvm", "1.11.0",
     "f4a801c647d4351327cd9e1ac4113e2be9ea37a64ab0abae269c25a52e28f35d"),
    ("org.jetbrains.kotlin", "kotlin-compiler-embeddable", "2.4.20",
     "cf97161430683fb9af96dc6a7017ffae1fe8737b80d12eee11f2fe3e76f8ded8"),
    ("org.jetbrains.kotlinx", "kotlinx-coroutines-core-jvm", "1.11.0",
     "d1d75aa01dffbb4d1c520e67e4c4e7f5f6174718e7cb4632412503f2f0e604fa"),
    ("org.tukaani", "xz", "1.12",
     "3e158a87bd73d8afb4b6e8239c013b7d049c48563f45860ce99cd2e448cf4a6b"),
]


def cache_root() -> Path:
    base = Path(os.environ.get("GRADLE_USER_HOME") or (Path.home() / ".gradle"))
    return base / "caches" / "modules-2" / "files-2.1"


def digest(path: Path) -> str:
    sha = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1 << 20), b""):
            sha.update(chunk)
    return sha.hexdigest()


def present(root: Path, group: str, artifact: str, version: str, expected: str) -> bool:
    # Gradle stores each file under an opaque hash directory, so any one-level-deep
    # .jar is a candidate. The digest decides, never the file name.
    for candidate in (root / group / artifact / version).glob("*/*.jar"):
        try:
            if digest(candidate) == expected:
                return True
        except OSError:
            continue
    return False


def fetch(root: Path, group: str, artifact: str, version: str,
          expected: str) -> tuple[bool, str]:
    if present(root, group, artifact, version, expected):
        return True, "already cached"
    url = (f"{CENTRAL}/{group.replace('.', '/')}/{artifact}/{version}/"
           f"{artifact}-{version}.jar")
    try:
        request = urllib.request.Request(url, headers={"User-Agent": "maplesu-ci"})
        with urllib.request.urlopen(request, timeout=180) as response:
            payload = response.read()
    except Exception as error:  # network, HTTP status, TLS
        return False, f"download failed: {error}"
    actual = hashlib.sha256(payload).hexdigest()
    if actual != expected:
        return False, f"sha256 mismatch: expected {expected}, got {actual}"
    slot = root / group / artifact / version / actual
    slot.mkdir(parents=True, exist_ok=True)
    (slot / f"{artifact}-{version}.jar").write_bytes(payload)
    return True, f"fetched {len(payload)} bytes"


def main(argv: list[str]) -> int:
    check_only = "--check" in argv
    root = cache_root()
    print(f"cache root: {root}")
    missing = 0
    for group, artifact, version, expected in ARTIFACTS:
        have = present(root, group, artifact, version, expected)
        if check_only:
            print(f"  [{'ok  ' if have else 'MISS'}] {group}:{artifact}:{version}")
            if not have:
                missing += 1
            continue
        ok, detail = fetch(root, group, artifact, version, expected)
        print(f"  [{'ok  ' if ok else 'FAIL'}] {group}:{artifact}:{version} - {detail}")
        if not ok:
            missing += 1
    if missing:
        print(f"{missing} artifact(s) unavailable", file=sys.stderr)
        return 1
    print("host dependencies ready" if not check_only else "host dependencies present")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
