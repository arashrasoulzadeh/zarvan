"""Verify an unsigned native desktop package and its bundled CLI."""
import hashlib
import platform
import os
import signal
from pathlib import Path
import subprocess
import sys
import tarfile
import tempfile
import zipfile


def run(*args, **kwargs):
    return subprocess.run(args, check=True, **kwargs)


def verify_macos_arch(binary, expected):
    # Query the actual slices rather than relying on lipo -verify_arch's
    # option ordering or on the architecture of a system executable.
    result = run("lipo", "-archs", str(binary), capture_output=True, text=True)
    architectures = result.stdout.split()
    print(f"{binary}: Mach-O slices {architectures}; expected {expected}")
    if expected not in architectures:
        raise RuntimeError(f"Unexpected macOS executable architecture: {architectures}")


def verify(kind, dist):
    suffix = {"linux": ".AppDir.tar.gz", "windows": "-windows.zip", "macos": ".dmg"}[kind]
    artifacts = list(dist.glob("*" + suffix))
    if len(artifacts) != 1:
        raise RuntimeError(f"Expected one {suffix} artifact, got {artifacts}")
    artifact = artifacts[0]
    with artifact.open("rb") as stream:
        actual = hashlib.file_digest(stream, "sha256").hexdigest()
    if actual != Path(str(artifact) + ".sha256").read_text().strip():
        raise RuntimeError("Checksum mismatch")
    with tempfile.TemporaryDirectory() as work:
        root = Path(work)
        mount = None
        try:
            if kind == "linux":
                with tarfile.open(artifact) as archive:
                    archive.extractall(root, filter="data")
                app = root / "EngineStudio.AppDir"
                cli = app / "usr/bin/zarvan/bin/zarvan"
                launch = ["xvfb-run", "-a", str(app / "AppRun")]
                binary = app / "usr/bin/zarvan_studio"
                with binary.open("rb") as stream:
                    header = stream.read(20)
                expected = {"x86_64": 62, "aarch64": 183}[platform.machine()]
                if header[:4] != b"\x7fELF" or int.from_bytes(header[18:20], "little") != expected:
                    raise RuntimeError("Unexpected Linux executable architecture")
                images = list(dist.glob("*.AppImage"))
                if len(images) != 1:
                    raise RuntimeError("Required AppImage missing")
                with images[0].open("rb") as stream:
                    digest = hashlib.file_digest(stream, "sha256").hexdigest()
                if digest != Path(str(images[0]) + ".sha256").read_text().strip():
                    raise RuntimeError("AppImage checksum mismatch")
                run(str(images[0]), "--appimage-extract", cwd=root, stdout=subprocess.DEVNULL)
                extracted = root / "squashfs-root"
                if not (extracted / "AppRun").is_file():
                    raise RuntimeError("AppImage launcher missing")
                launch = ["xvfb-run", "-a", str(extracted / "AppRun")]
                if not (app / "engine-studio.png").read_bytes().startswith(b"\x89PNG\r\n\x1a\n"):
                    raise RuntimeError("Invalid AppDir icon")
            elif kind == "windows":
                with zipfile.ZipFile(artifact) as archive:
                    if archive.testzip() is not None:
                        raise RuntimeError("Corrupt ZIP")
                    archive.extractall(root)
                app = root
                cli = app / "zarvan/bin/zarvan.exe"
                executable = app / "zarvan_studio.exe"
                with executable.open("rb") as stream:
                    if stream.read(2) != b"MZ":
                        raise RuntimeError("Invalid PE executable")
                    stream.seek(60)
                    offset = int.from_bytes(stream.read(4), "little")
                    stream.seek(offset)
                    if stream.read(4) != b"PE\0\0":
                        raise RuntimeError("Invalid PE header")
                    machine = int.from_bytes(stream.read(2), "little")
                    expected = {"AMD64": 0x8664, "ARM64": 0xaa64}[platform.machine().upper()]
                    if machine != expected:
                        raise RuntimeError("Unexpected Windows executable architecture")
                launch = [str(executable)]
            else:
                run("hdiutil", "verify", str(artifact))
                mount = root / "mount"
                mount.mkdir()
                run("hdiutil", "attach", str(artifact), "-readonly", "-nobrowse",
                    "-mountpoint", str(mount))
                app = mount / "zarvan_studio.app"
                cli = app / "Contents/Resources/zarvan/bin/zarvan"
                launch = [str(app / "Contents/MacOS/zarvan_studio")]
                verify_macos_arch(Path(launch[0]), platform.machine())
            run(str(cli), "--help", timeout=60, cwd=root)
            template = cli.parent.parent / "templates/default_game/pubspec.yaml.tmpl"
            if not template.is_file():
                raise RuntimeError("Missing bundled template")
            run(str(cli), "create", "release_smoke", "--output-dir", str(root), timeout=600, cwd=root)
            if not (root / "release_smoke/assets/levels/main.level.json").is_file():
                raise RuntimeError("Bundled template did not scaffold the expected project")
            startup_log = root / "startup.log"
            log_stream = startup_log.open("wb")
            try:
                process = subprocess.Popen(launch, cwd=app, start_new_session=(os.name != "nt"), stdout=log_stream, stderr=subprocess.STDOUT)
            finally:
                log_stream.close()
            try:
                status = process.wait(timeout=12)
                raise RuntimeError(f"Studio exited during startup: {status}")
            except subprocess.TimeoutExpired:
                print(f"{kind}: Studio survived startup smoke")
            finally:
                if process.poll() is None:
                    if os.name == "nt":
                        process.terminate()
                    else:
                        os.killpg(process.pid, signal.SIGTERM)
                    try:
                        process.wait(timeout=10)
                    except subprocess.TimeoutExpired:
                        if os.name == "nt":
                            process.kill()
                        else:
                            os.killpg(process.pid, signal.SIGKILL)
                        process.wait()
            output = startup_log.read_text(encoding="utf-8", errors="replace")
            print(output, end="")
            if "Unhandled Exception:" in output or "Unhandled exception:" in output:
                raise RuntimeError("Unhandled exception during Studio startup")
        finally:
            if mount is not None:
                run("hdiutil", "detach", str(mount))


if __name__ == "__main__":
    verify(sys.argv[1], Path(sys.argv[2]).resolve())
