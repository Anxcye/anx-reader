#!/usr/bin/env python3
"""Verify and collect the canonical unsigned Flutter HarmonyOS outputs."""

from pathlib import Path
import hashlib
import io
import shutil
import zipfile


def _one_package(directory: Path, suffix: str) -> Path:
    packages = sorted(
        p for p in directory.glob(f"*-unsigned.{suffix}")
        if p.is_file() and p.stat().st_size > 0
    )
    if len(packages) != 1:
        raise SystemExit(f"Expected one unsigned .{suffix} in {directory}; found {len(packages)}")
    return packages[0]


def _verify_arm64_hap(archive: zipfile.ZipFile) -> None:
    if archive.testzip() is not None:
        raise SystemExit("HAP contains a corrupt ZIP member")
    name = "libs/arm64-v8a/libapp.so"
    if name not in archive.namelist():
        raise SystemExit("HAP is missing its ARM64 Flutter application")
    with archive.open(name) as library:
        header = library.read(20)
    # ELF64, little endian, AArch64 (machine ID 183).
    if header[:6] != b"\x7fELF\x02\x01" or header[18:20] != b"\xb7\x00":
        raise SystemExit("HAP contains an invalid ARM64 application library")


def collect(build_root: Path, output: Path) -> None:
    hap = _one_package(build_root / "hap", "hap")
    app = _one_package(build_root / "app", "app")
    with zipfile.ZipFile(hap) as archive:
        _verify_arm64_hap(archive)
    with zipfile.ZipFile(app) as archive:
        if archive.testzip() is not None:
            raise SystemExit("APP contains a corrupt ZIP member")
        embedded_haps = [name for name in archive.namelist() if name.endswith(".hap")]
        if not embedded_haps:
            raise SystemExit("APP is missing its packaged HAP")
        for member in embedded_haps:
            with zipfile.ZipFile(io.BytesIO(archive.read(member))) as embedded:
                _verify_arm64_hap(embedded)

    output.mkdir(parents=True, exist_ok=True)
    for package in (hap, app):
        destination = output / package.name
        shutil.copy2(package, destination)
        digest = hashlib.sha256()
        with destination.open("rb") as source:
            for block in iter(lambda: source.read(1024 * 1024), b""):
                digest.update(block)
        print(f"{destination}: {destination.stat().st_size} bytes sha256={digest.hexdigest()}")


if __name__ == "__main__":
    collect(Path("build/ohos"), Path("build/ohos-artifacts"))
