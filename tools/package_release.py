#!/usr/bin/env python3
"""Package deterministic Sema release archives for Windows, Apple macOS, and Linux."""

from __future__ import annotations

import argparse
import hashlib
import os
import shutil
import stat
import tarfile
import tempfile
import zipfile
from pathlib import Path

BINS = ["sema", "sema-gui", "sema_cc", "sema-distill"]
DATA_FILES = [
    "swahili.distilled.jsonl",
    "terms.clinical.tsv",
    "terms.core.tsv",
    "terms.general.tsv",
]
DOC_FILES = ["LICENSE", "DATA-LICENSE", "DATA-SOURCES", "NOTICE", "README.md"]


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def write_windows_launcher(pack_dir: Path, version: str) -> None:
    bat = (
        "@echo off\r\n"
        f"title Sema Studio ({version})\r\n"
        "setlocal\r\n"
        "set \"SEMA_DATA_DIR=%~dp0data\"\r\n"
        "\"%~dp0sema-gui.exe\" %*\r\n"
        "if errorlevel 1 (\r\n"
        "  echo.\r\n"
        "  echo Sema Studio exited with an error.\r\n"
        "  pause\r\n"
        ")\r\n"
    )
    (pack_dir / "Launch Sema Studio.bat").write_text(bat, encoding="ascii")


def write_macos_launchers(pack_dir: Path, version: str) -> None:
    cmd = (
        "#!/usr/bin/env bash\n"
        "DIR=\"$(cd \"$(dirname \"$0\")\" && pwd)\"\n"
        "export SEMA_DATA_DIR=\"$DIR/data\"\n"
        "exec \"$DIR/sema-gui\" \"$@\"\n"
    )
    cmd_path = pack_dir / "Launch Sema Studio.command"
    cmd_path.write_text(cmd, encoding="ascii", newline="\n")
    cmd_path.chmod(cmd_path.stat().st_mode | stat.S_IXUSR | stat.S_IXGRP | stat.S_IXOTH)

    app_dir = pack_dir / "Sema Studio.app" / "Contents"
    (app_dir / "MacOS").mkdir(parents=True, exist_ok=True)
    (app_dir / "Resources" / "data").mkdir(parents=True, exist_ok=True)
    for name in DATA_FILES:
        src = pack_dir / "data" / name
        if src.is_file():
            shutil.copy2(src, app_dir / "Resources" / "data" / name)

    ver_clean = version.lstrip("v")
    plist = f"""<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key>
  <string>Sema Studio</string>
  <key>CFBundleDisplayName</key>
  <string>Sema Studio</string>
  <key>CFBundleIdentifier</key>
  <string>org.namaresearchlab.sema.studio</string>
  <key>CFBundleVersion</key>
  <string>{ver_clean}</string>
  <key>CFBundleShortVersionString</key>
  <string>{ver_clean}</string>
  <key>CFBundleExecutable</key>
  <string>sema-studio</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>LSMinimumSystemVersion</key>
  <string>11.0</string>
</dict>
</plist>
"""
    (app_dir / "Info.plist").write_text(plist, encoding="utf-8", newline="\n")
    app_exec = (
        "#!/usr/bin/env bash\n"
        "CONTENTS_DIR=\"$(cd \"$(dirname \"$0\")/..\" && pwd)\"\n"
        "PACK_DIR=\"$(cd \"$CONTENTS_DIR/../..\" && pwd)\"\n"
        "export SEMA_DATA_DIR=\"$CONTENTS_DIR/Resources/data\"\n"
        "if [ -x \"$PACK_DIR/sema-gui\" ]; then\n"
        "  exec \"$PACK_DIR/sema-gui\" \"$@\"\n"
        "elif command -v sema-gui >/dev/null 2>&1; then\n"
        "  exec sema-gui \"$@\"\n"
        "fi\n"
    )
    exec_path = app_dir / "MacOS" / "sema-studio"
    exec_path.write_text(app_exec, encoding="ascii", newline="\n")
    exec_path.chmod(exec_path.stat().st_mode | stat.S_IXUSR | stat.S_IXGRP | stat.S_IXOTH)


def package(repo_root: Path, platform: str, version: str, bin_dir: Path, out_dir: Path) -> Path:
    out_dir.mkdir(parents=True, exist_ok=True)
    is_win = platform.startswith("windows")
    is_mac = platform.startswith("macos")
    ext = ".exe" if is_win else ""
    pack_name = f"sema-{version}-{platform}"

    with tempfile.TemporaryDirectory() as tmp:
        stage = Path(tmp) / pack_name
        (stage / "data").mkdir(parents=True, exist_ok=True)

        for b in BINS:
            src = bin_dir / f"{b}{ext}"
            if not src.is_file():
                raise FileNotFoundError(f"Missing binary: {src}")
            dst = stage / f"{b}{ext}"
            shutil.copy2(src, dst)
            if not is_win:
                dst.chmod(dst.stat().st_mode | stat.S_IXUSR | stat.S_IXGRP | stat.S_IXOTH)

        for d in DATA_FILES:
            src = repo_root / "data" / d
            if src.is_file():
                shutil.copy2(src, stage / "data" / d)

        for doc in DOC_FILES:
            src = repo_root / doc
            if src.is_file():
                shutil.copy2(src, stage / doc)

        if is_win:
            write_windows_launcher(stage, version)
            shutil.copy2(repo_root / "install.ps1", stage / "install.ps1")
            out_path = out_dir / f"{pack_name}.zip"
            with zipfile.ZipFile(out_path, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=9) as zf:
                for p in sorted(stage.rglob("*")):
                    if p.is_file():
                        zf.write(p, p.relative_to(stage.parent))
        else:
            shutil.copy2(repo_root / "install.sh", stage / "install.sh")
            if is_mac:
                write_macos_launchers(stage, version)
            out_path = out_dir / f"{pack_name}.tar.gz"
            with tarfile.open(out_path, "w:gz", compresslevel=9) as tf:
                tf.add(stage, arcname=pack_name)

    digest = sha256_file(out_path)
    print(f"Packaged {out_path} ({out_path.stat().st_size:,} bytes, sha256={digest})")
    return out_path


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--platform", required=True)
    parser.add_argument("--version", default="v0.2.6")
    parser.add_argument("--bin-dir", required=True)
    parser.add_argument("--out-dir", required=True)
    args = parser.parse_args()

    repo_root = Path(__file__).resolve().parent.parent
    package(
        repo_root=repo_root,
        platform=args.platform,
        version=args.version,
        bin_dir=Path(args.bin_dir),
        out_dir=Path(args.out_dir),
    )


if __name__ == "__main__":
    main()
