"""Verified Astral film downloads. Uses only the Python standard library."""
import hashlib
import json
import os
from pathlib import Path
import shutil
import tempfile
import time
from urllib.request import Request, urlopen
from urllib.parse import urlsplit

VERSION = "1.0.0"
ASSETS = Path(__file__).resolve().parents[1] / "assets"
CATALOG = json.loads((ASSETS / "media.json").read_text(encoding="utf-8"))
EDITIONS = CATALOG["editions"]
BASE = "https://github.com/sea-hellow/codex-astral-boot/releases/download/v" + VERSION + "/"
MIB = 1024**2


def digest(path):
    if path.is_symlink() or not path.is_file():
        raise ValueError(f"Expected a regular file: {path}")
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(MIB), b""):
            h.update(chunk)
    return h.hexdigest()


def verify(path, info):
    if path.is_symlink() or path.stat().st_size != info["bytes"] or digest(path) != info["sha256"]:
        raise ValueError(f"Size or SHA-256 mismatch for {info['name']}")


def validate(edition):
    info = EDITIONS[edition]
    if CATALOG["release"] != "v" + VERSION or info["name"] != f"astral-vi-{edition}.mp4":
        raise ValueError("Unexpected release manifest")
    parts = info.get("parts", [info])
    if sum(p["bytes"] for p in parts) != info["bytes"]:
        raise ValueError("Unexpected part sizes")
    for i, part in enumerate(parts, 1):
        suffix = (".%03d" % i) if "parts" in info else ""
        if part["name"] != info["name"] + suffix or part["bytes"] <= 0:
            raise ValueError("Unexpected part in catalog")
    return info, parts


def receive(part, path):
    """Retry only this part, keeping verified bytes in the output stream."""
    for attempt in range(3):
        try:
            req = Request(BASE + part["name"], headers={"User-Agent": "Codex-Astral/1.0"})
            with urlopen(req, timeout=90) as response:
                if urlsplit(response.geturl()).scheme != "https":
                    raise ValueError("HTTPS required for release downloads")
                with path.open("xb") as out:
                    remaining = part["bytes"]
                    while remaining:
                        buf = response.read(min(MIB, remaining))
                        if not buf:
                            raise OSError("Incomplete transfer")
                        remaining -= len(buf)
                        out.write(buf)
                    if response.read(1):
                        raise ValueError("Unexpected extra bytes")
            verify(path, part)
            return
        except (OSError, ValueError) as exc:
            path.unlink(missing_ok=True)
            if attempt == 2:
                raise RuntimeError(f"Cannot download {part['name']}. Use --video for an offline copy.") from exc
            time.sleep(2 * (attempt + 1))


def fetch(destination, edition, video=None):
    """Write a new file in a private staging directory, or verify an existing copy."""
    info, parts = validate(edition)
    if destination.is_symlink():
        raise ValueError("Refusing a symlink destination")
    if destination.exists():
        verify(destination, info)
        return destination
    if video and video.is_symlink():
        raise ValueError("Pass the local movie or parts folder directly")
    with tempfile.TemporaryDirectory(prefix=".astral-", dir=destination.parent) as tmp:
        stage = Path(tmp) / "assembled.mp4"
        if video and video.is_file():
            shutil.copyfile(video, stage)
        else:
            with stage.open("xb") as out:
                for i, part in enumerate(parts, 1):
                    print(f"{info['name']}  {i}/{len(parts)}", flush=True)
                    if video:
                        source = video / part["name"]
                        verify(source, part)
                    else:
                        source = Path(tmp) / "current.part"
                        receive(part, source)
                    with source.open("rb") as f:
                        shutil.copyfileobj(f, out, MIB)
                    if not video:
                        source.unlink()
        verify(stage, info)
        # A link publishes the complete file without overwriting a concurrent download.
        try:
            os.link(stage, destination)
        except FileExistsError:
            verify(destination, info)
        except OSError:
            # Some removable drives disallow hard links. Keep exclusive creation there.
            with destination.open("xb") as out:
                try:
                    with stage.open("rb") as f:
                        shutil.copyfileobj(f, out, MIB)
                except BaseException:
                    out.close()
                    destination.unlink(missing_ok=True)
                    raise
            verify(destination, info)
    return destination
