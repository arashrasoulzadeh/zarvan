"""Verify an unsigned native desktop package and its bundled CLI."""
import hashlib
from pathlib import Path
import subprocess
import sys
import tarfile
import tempfile
import zipfile


def run(*args, **kwargs):
    return subprocess.run(args, check=True, **kwargs)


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
                run("file", str(app / "usr/bin/zarvan_studio"))
                if not (app / "engine-studio.png").read_bytes().startswith(b"\x89PNG\r\n\x1a\n"):
                    raise RuntimeError("Invalid AppDir icon")
            elif kind == "windows":
                with zipfile.ZipFile(artifact) as archive:
                    if archive.testzip() is not None:
                        raise RuntimeError("Corrupt ZIP")
                    archive.extractall(root)
                app = root
                cli = app / "zarvan/bin/zarvan.exe"
                launch = [str(app / "zarvan_studio.exe")]
            else:
                run("hdiutil", "verify", str(artifact))
                mount = root / "mount"
                mount.mkdir()
                run("hdiutil", "attach", str(artifact), "-readonly", "-nobrowse",
                    "-mountpoint", str(mount))
                app = mount / "zarvan_studio.app"
                cli = app / "Contents/Resources/zarvan/bin/zarvan"
                launch = [str(app / "Contents/MacOS/zarvan_studio")]
                run("file", launch[0])
            run(str(cli), "--help", timeout=60, cwd=root)
            template = cli.parent.parent / "templates/default_game/pubspec.yaml.tmpl"
            if not template.is_file():
                raise RuntimeError("Missing bundled template")
            run(str(cli), "create", "release_smoke", "--output-dir", str(root), timeout=600, cwd=root)
            if not (root / "release_smoke/assets/levels/main.level.json").is_file():
                raise RuntimeError("Bundled template did not scaffold the expected project")
            process = subprocess.Popen(launch, cwd=app)
            try:
                status = process.wait(timeout=12)
                raise RuntimeError(f"Studio exited during startup: {status}")
            except subprocess.TimeoutExpired:
                print(f"{kind}: Studio survived startup smoke")
            finally:
                if process.poll() is None:
                    process.terminate()
                    try:
                        process.wait(timeout=10)
                    except subprocess.TimeoutExpired:
                        process.kill()
                        process.wait()
        finally:
            if mount is not None:
                run("hdiutil", "detach", str(mount))


if __name__ == "__main__":
    verify(sys.argv[1], Path(sys.argv[2]).resolve())
