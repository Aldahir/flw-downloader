#!/usr/bin/env python3
"""Gera os instaladores Android de uma versão, com nome e SHA-256.

    python3 tools/release.py                 # compila a versão atual
    python3 tools/release.py --bump patch    # 1.1.0 -> 1.1.1 e compila
    python3 tools/release.py --bump minor    # 1.1.0 -> 1.2.0 e compila

Os ficheiros ficam em dist/ e carregam-se em /admin > Versões da app.
"""
import argparse
import hashlib
import re
import shutil
import subprocess
from datetime import date
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PUBSPEC = ROOT / "pubspec.yaml"
APP_VERSION = ROOT / "lib" / "app_version.dart"
SERVER = "https://api.twoceansmining.ao"
TARGETS = {"arm64-v8a": "android-arm64", "armeabi-v7a": "android-arm"}


def current():
    match = re.search(r"^version: (\d+)\.(\d+)\.(\d+)\+(\d+)$", PUBSPEC.read_text(), re.M)
    if not match:
        raise SystemExit("Não encontrei 'version: X.Y.Z+N' no pubspec.yaml.")
    return [int(v) for v in match.groups()]


def bump(part):
    major, minor, patch, build = current()
    if part == "major":
        major, minor, patch = major + 1, 0, 0
    elif part == "minor":
        minor, patch = minor + 1, 0
    else:
        patch += 1
    name, build = f"{major}.{minor}.{patch}", build + 1
    PUBSPEC.write_text(re.sub(r"^version: .*$", f"version: {name}+{build}", PUBSPEC.read_text(), flags=re.M))
    text = APP_VERSION.read_text()
    for key, value in (("name", f"'{name}'"), ("build", build), ("releaseYear", date.today().year)):
        text = re.sub(rf"(static const {key} = )[^;]+;", rf"\g<1>{value};", text)
    APP_VERSION.write_text(text)


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--bump", choices=("patch", "minor", "major"))
    parser.add_argument("--server", default=SERVER)
    args = parser.parse_args()
    if args.bump:
        bump(args.bump)
    major, minor, patch, build = current()
    version = f"{major}.{minor}.{patch}"
    if not (ROOT / "android" / "key.properties").exists():
        print("AVISO: sem android/key.properties o APK é assinado com a chave de testes deste computador.")
    dist = ROOT / "dist"
    dist.mkdir(exist_ok=True)
    for abi, target in TARGETS.items():
        subprocess.run(
            ["flutter", "build", "apk", "--release", "--target-platform", target,
             f"--split-debug-info=build/symbols/{version}", f"--dart-define=API_URL={args.server}"],
            cwd=ROOT, check=True)
        apk = dist / f"flw-downloader-{version}-{abi}.apk"
        shutil.copy2(ROOT / "build" / "app" / "outputs" / "flutter-apk" / "app-release.apk", apk)
        digest = hashlib.sha256(apk.read_bytes()).hexdigest()
        print(f"{apk.name}  {apk.stat().st_size / 1048576:.1f} MB\n  sha256 {digest}")
    print(f"Versão {version}, compilação {build}.")


if __name__ == "__main__":
    main()
