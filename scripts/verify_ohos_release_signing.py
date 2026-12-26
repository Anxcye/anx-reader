#!/usr/bin/env python3
"""Verify release signatures and stage only trusted Alpha/Beta HAPs for distribution."""

import base64
import hashlib
import io
import json
import os
from pathlib import Path, PurePosixPath
import re
import ssl
import shutil
import socket
import stat
import subprocess
import sys
import tempfile
import zipfile

EXPECTED_CERT = "952a270ee53112faa98edb44e8b7da4392eb98d2491ca12dcf61647632318ed8"
EXPECTED_PROFILE = "5452141d2b1d41b26013d033f91af0dde22160d461b945acb7f25655db838e48"
EXPECTED_BUNDLE = "com.anxcye.anxreader"
CONFIG_NAME = "AnxReaderRelease"


class SigningFailure(Exception):
    """Only operator-safe messages are included in this exception."""


def require(condition, safe_message):
    if not condition:
        raise SigningFailure(safe_message)


def sha256(path):
    h = hashlib.sha256()
    with path.open("rb") as f:
        for block in iter(lambda: f.read(1024 * 1024), b""):
            h.update(block)
    return h.hexdigest()


def certificate_fingerprints(path):
    raw = path.read_bytes()
    parts = re.findall(
        rb"-----BEGIN CERTIFICATE-----[\s\S]*?-----END CERTIFICATE-----", raw
    )
    der = [ssl.PEM_cert_to_DER_cert(p.decode("ascii")) for p in parts] if parts else [raw]
    return {hashlib.sha256(p).hexdigest() for p in der}


def extract_bundle(encoded, destination):
    require(0 < len(encoded) < 48 * 1024, "Missing or oversized signing Secret")
    data = base64.b64decode(encoded, validate=True)
    required = {"release.p12", "release.cer", "release.p7b", "signing-config.json"}
    seen = set()
    material_count = 0
    with zipfile.ZipFile(io.BytesIO(data)) as archive:
        require(sum(x.file_size for x in archive.infolist()) < 64 * 1024,
                "Unexpected signing bundle size")
        for item in archive.infolist():
            name = item.filename
            path = PurePosixPath(name)
            require(not path.is_absolute() and ".." not in path.parts and "\\" not in name,
                    "Unsafe signing bundle path")
            require(not item.is_dir() and not stat.S_ISLNK(item.external_attr >> 16)
                    and name not in seen, "Unsafe signing bundle entry")
            require(name in required or (len(path.parts) >= 2 and path.parts[0] == "material"),
                    "Unexpected signing bundle entry")
            seen.add(name)
            material_count += name.startswith("material/")
            p = destination.joinpath(*path.parts)
            p.parent.mkdir(parents=True, exist_ok=True)
            p.write_bytes(archive.read(item))
            p.chmod(0o600)
    require(required.issubset(seen) and material_count > 0, "Incomplete signing bundle")
    require(EXPECTED_CERT in certificate_fingerprints(destination / "release.cer"),
            "Release certificate identity does not match")
    require(sha256(destination / "release.p7b") == EXPECTED_PROFILE,
            "Release profile identity does not match")
    config = json.loads((destination / "signing-config.json").read_text())
    require(config.get("name") == CONFIG_NAME and config.get("type") == "HarmonyOS",
            "Unexpected release signing configuration")
    material = config.get("material", {})
    require(set(material) == {"storeFile", "certpath", "profile", "keyAlias",
                              "signAlg", "storePassword", "keyPassword"},
            "Unexpected release material fields")
    require(material.get("signAlg") == "SHA256withECDSA" and bool(material.get("keyAlias")),
            "Unexpected release signing algorithm or alias")
    for field in ("storePassword", "keyPassword"):
        v = material.get(field)
        require(isinstance(v, str) and len(v) >= 32 and len(v) % 2 == 0
                and re.fullmatch(r"[0-9A-Fa-f]+", v), "Expected DevEco encrypted passwords")
    for field, filename in (("storeFile", "release.p12"),
                            ("certpath", "release.cer"), ("profile", "release.p7b")):
        require(material[field] == filename, "Unexpected portable signing path")
        material[field] = str(destination / filename)
    return config


def run_restricted(command, root, log, phase):
    """Do not emit raw signing/build logs, which could include encrypted inputs."""
    with log.open("wb") as output:
        proc = subprocess.run(command, cwd=root, stdin=subprocess.DEVNULL,
                              stdout=output, stderr=subprocess.STDOUT, check=False)
    if proc.returncode:
        # Only known task identifiers and numerical DevEco error codes are reported.
        text = log.read_text(errors="replace")
        codes = sorted(set(re.findall(r"(?<!\d)00[0-9]{6}(?!\d)", text)))[:12]
        stages = sorted(set(re.findall(r"\b(?:SignHap|SignApp|PackageHap|PackageApp|PreBuildApp|PreBuild|CompileArkTS)\b", text)))
        lower = text.lower()
        classifications = []
        for needle, label in (("signing material", "signing-material"),
                              ("password", "password-configuration"),
                              ("network", "network"),
                              ("connection refused", "connection-refused"),
                              ("enoent", "missing-file"),
                              ("signature_error", "signature-error"),
                              ("sdk", "sdk"),
                              ("certificate", "certificate")):
            if needle in lower:
                classifications.append(label)
        raise SigningFailure(f"{phase} failed (exit={proc.returncode}, codes={codes}, "
                             f"tasks={stages}, categories={classifications}); raw log suppressed")
    print(f"{phase} completed")


def confirm_hap_identity(archive, version, build):
    require(archive.testzip() is None, "Signed package ZIP integrity check failed")
    info = json.loads(archive.read("module.json"))["app"]
    require(info["bundleName"] == EXPECTED_BUNDLE and info["versionName"] == version
            and info["versionCode"] == build and info.get("debug") is False,
            "Signed package application identity mismatch")
    with archive.open("libs/arm64-v8a/libapp.so") as lib:
        head = lib.read(20)
    require(head[:6] == b"\x7fELF\x02\x01" and head[18:20] == b"\xb7\x00",
            "Signed HAP does not contain the ARM64 Flutter application")


def verify_signed_package(package, jar, temp, version, build, kind):
    cert = temp / f"{kind}-verification.cer"
    profile = temp / f"{kind}-verification.p7b"
    run_restricted(
        ["java", "-jar", str(jar), "verify-app", "-inFile", str(package),
         "-outCertChain", str(cert), "-outProfile", str(profile)],
        package.parent, temp / f"{kind}-verify.log", f"{kind} verify-app"
    )
    require(cert.is_file() and profile.is_file(), "Verifier did not export signature metadata")
    require(EXPECTED_CERT in certificate_fingerprints(cert),
            "Signed package release certificate fingerprint mismatch")
    require(sha256(profile) == EXPECTED_PROFILE, "Signed package release profile mismatch")
    with zipfile.ZipFile(package) as archive:
        if kind == "HAP":
            confirm_hap_identity(archive, version, build)
        else:
            require(archive.testzip() is None, "Signed APP ZIP integrity check failed")
            members = [n for n in archive.namelist() if n.endswith(".hap")]
            require(len(members) == 1, "Unexpected signed APP module count")
            with zipfile.ZipFile(io.BytesIO(archive.read(members[0]))) as nested:
                confirm_hap_identity(nested, version, build)
    print(f"{kind}: correct release certificate/profile, bundle={EXPECTED_BUNDLE}, "
          f"version={version}+{build}, bytes={package.stat().st_size}, sha256={sha256(package)}")


def cleanup_packages(root):
    # Only disposable CI outputs; do not search source, dependencies, or the
    # developer's Mac. Only an explicitly staged and verified prerelease HAP is published.
    for directory in (root / "build/ohos", root / "ohos/build",
                      root / "ohos/entry/build"):
        for extension in ("*.hap", "*.app"):
            for p in directory.rglob(extension):
                if p.is_file() and not p.is_symlink():
                    p.unlink()


def main():
    # Explicitly refuse local use and arbitrary refs/events.
    root = Path(os.environ["GITHUB_WORKSPACE"]).resolve()
    event = os.getenv("GITHUB_EVENT_NAME")
    ref = os.getenv("GITHUB_REF")
    tag = os.getenv("GITHUB_REF_NAME", "")
    prerelease = re.fullmatch(r"v([0-9]+\.[0-9]+\.[0-9]+)-(alpha|beta)\.[0-9]+", tag)
    is_prerelease = event == "push" and prerelease is not None and ref == f"refs/tags/{tag}"
    is_manual = event == "workflow_dispatch" and ref == "refs/heads/develop"
    require(os.getenv("GITHUB_ACTIONS") == "true" and os.getenv("CI") == "true"
            and os.getenv("GITHUB_REPOSITORY") == "Anxcye/anx-reader"
            and os.getenv("GITHUB_ACTOR") == "Anxcye"
            and os.getenv("GITHUB_TRIGGERING_ACTOR") == "Anxcye"
            and (is_manual or is_prerelease)
            and root == Path.cwd().resolve() and os.getuid() != 0,
            "Signing verification is restricted to owner-triggered trusted CI")
    # This network namespace must have only loopback, not a route outside CI.
    require({name for _, name in socket.if_nameindex()} == {"lo"},
            "Signing requires a network-isolated process")
    os.umask(0o077)
    match = re.search(r"^version:\s*([0-9]+\.[0-9]+\.[0-9]+)\+([0-9]+)\s*$",
                      (root / "pubspec.yaml").read_text(), re.M)
    require(match is not None, "Unrecognized application version")
    version, build = match.group(1), int(match.group(2))
    require(not is_prerelease or prerelease.group(1) == version, "Prerelease tag and package version mismatch")
    profile = root / "ohos/build-profile.json5"
    require(not profile.is_symlink() and profile.is_file(), "Expected disposable build profile")
    require(subprocess.run(["git", "check-ignore", "-q", str(profile)], cwd=root).returncode == 0,
            "Signing profile must be ignored by Git")
    original = profile.read_bytes()
    config = json.loads(original)
    require(config["app"]["signingConfigs"] == [], "Expected unsigned project configuration")
    products = [p for p in config["app"]["products"] if p["name"] == "default"]
    require(len(products) == 1 and not products[0].get("signingConfig"),
            "Expected unsigned default product")
    jar = Path(os.environ["DEVECO_SDK_HOME"]) / "default/openharmony/toolchains/lib/hap-sign-tool.jar"
    require(jar.is_file(), "Official DevEco signing verifier is absent")
    try:
        with tempfile.TemporaryDirectory(prefix="ohos-release-", dir=os.environ["RUNNER_TEMP"]) as d:
            temp = Path(d)
            config["app"]["signingConfigs"] = [extract_bundle(sys.stdin.buffer.read(48 * 1024 + 1), temp)]
            products[0]["signingConfig"] = CONFIG_NAME
            profile.chmod(0o600)
            profile.write_text(json.dumps(config), encoding="utf-8")
            for kind in ("hap", "app"):
                run_restricted(
                    ["flutter", "--no-version-check", "build", kind, "--release", "--no-pub",
                     "--codesign", "--target-platform=ohos-arm64", "--dart-define=isOhosStore=true"],
                    root, temp / f"{kind}-sign.log", f"{kind.upper()} DevEco signing"
                )
            haps = sorted((root / "build/ohos/hap").glob("*-signed.hap"))
            apps = sorted((root / "build/ohos/app").glob("*-signed.app"))
            require(len(haps) == 1 and len(apps) == 1, "Expected one signed HAP and APP")
            verify_signed_package(haps[0], jar, temp, version, build, "HAP")
            verify_signed_package(apps[0], jar, temp, version, build, "APP")
            if is_prerelease:
                # Both outputs have passed official signature verification before staging.
                # Only the HAP is authorized for prerelease distribution; never stage the APP.
                staging = Path(os.environ["RUNNER_TEMP"]) / "ohos-verified-prerelease"
                staging.mkdir(mode=0o700, exist_ok=False)
                destination = staging / f"AnxReader-{tag}-harmonyos-arm64-signed.hap"
                shutil.copyfile(haps[0], destination)
                require(sha256(destination) == sha256(haps[0]), "Staged HAP checksum mismatch")
                print(f"Verified signed prerelease HAP staged: {destination.name}")
    finally:
        profile.write_bytes(original)
        cleanup_packages(root)
    if is_prerelease:
        print("Signature validation passed; only verified HAP retained for prerelease artifact. APP, credentials and restricted logs removed.")
    else:
        print("Signature validation passed; credentials, signed packages and restricted logs removed.")


if __name__ == "__main__":
    try:
        main()
    except SigningFailure as e:
        print(f"::error::{e}", file=sys.stderr)
        sys.exit(1)
    except Exception as e:
        # Do not print exception messages or a traceback: they can expose secret
        # input or path contents. Only the exception class is operator-safe.
        print(f"::error::Signing verification failed safely ({type(e).__name__})", file=sys.stderr)
        sys.exit(1)
