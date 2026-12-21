"""Install the mpv adapter on macOS/Linux or download a checked film anywhere."""
import argparse
import json
import os
from pathlib import Path
import plistlib
import shlex
import shutil
import sys
import tempfile

sys.dont_write_bytecode = True
from media import EDITIONS, VERSION, digest, fetch, verify
from runner import KEYS, start_movie, wait_for_movie

OWNER = "codex-astral-boot/1"
HOME = Path.home()
ROOT = HOME / ".codex-astral-boot"
SOURCE = Path(__file__).resolve().with_name("runner.py")
MAC = sys.platform == "darwin"
MANAGED = {"runner.py", "input.conf", "install.json", "startup.mp4"}


def link_path():
    if MAC:
        return HOME / "Desktop" / "Codex Astral.app"
    return HOME / ".local/share/applications/codex-astral-boot.desktop"


def regular(path, directory=False):
    if path.is_symlink() or not (path.is_dir() if directory else path.is_file()):
        raise ValueError(f"Unexpected file or symlink: {path}")


def executable(arg):
    path = Path(arg).expanduser().resolve(strict=True)
    if not path.is_file() or not os.access(path, os.X_OK):
        raise ValueError(f"Executable required: {path}")
    return str(path)


def player_path():
    value = shutil.which("mpv")
    if not value and MAC:
        for p in ("/opt/homebrew/bin/mpv", "/usr/local/bin/mpv", "/Applications/mpv.app/Contents/MacOS/mpv"):
            if Path(p).is_file():
                value = p
                break
    if not value:
        raise ValueError("mpv is required for this adapter. Install it first or use download.")
    return executable(value)


def find_target(specified):
    if MAC:
        choices = [specified] if specified else [Path("/Applications/Codex.app"), HOME / "Applications/Codex.app"]
        for item in choices:
            p = Path(item).expanduser().resolve()
            if p.suffix.lower() == ".app" and (p / "Contents/Info.plist").is_file():
                if p != link_path().resolve():
                    return str(p)
        raise ValueError("Select an existing Codex.app bundle with --target.")
    if not specified:
        raise ValueError("Linux requires --target /absolute/path/to/the/desktop-GUI. Do not use the CLI.")
    return executable(specified)


def desktop_arg(text):
    if any(c in text for c in "\r\n\0"):
        raise ValueError("Unsupported launch path")
    text = text.replace("%", "%%")
    text = "".join(("\\" if c in '"\\$\x60' else "") + c for c in text)
    return '"' + text.replace("\\", "\\\\") + '"'


def entry_content(python):
    args = [python, "-I", "-B", str(ROOT / "runner.py")]
    if MAC:
        script = "#!/bin/sh\nexec " + " ".join(shlex.quote(x) for x in args) + "\n"
        info = {"CFBundleExecutable": "Astral", "CFBundleName": "Codex Astral",
                "CFBundleIdentifier": "io.github.sea-hellow.codex-astral-boot",
                "CFBundlePackageType": "APPL", "CFBundleVersion": "1", "LSUIElement": True}
        return {"Contents/Info.plist": plistlib.dumps(info), "Contents/MacOS/Astral": script.encode()}
    command = " ".join(desktop_arg(a) for a in args)
    text = ("[Desktop Entry]\nType=Application\nName=Codex Astral\n"
            "Comment=Starflight VI and Codex\nTerminal=false\nCategories=Development;\nExec=" + command + "\n")
    return {"": text.encode()}


def entry_file(entry, key):
    return entry / key if key else entry


def check_entry(entry, python):
    expected = entry_content(python)
    if MAC:
        regular(entry, True)
        for rel, entries in {"": {"Contents"}, "Contents": {"Info.plist", "MacOS"},
                             "Contents/MacOS": {"Astral"}}.items():
            folder = entry / rel
            regular(folder, True)
            if {p.name for p in folder.iterdir()} != entries:
                raise ValueError("Extra files in the application bundle. Nothing removed.")
    for key, data in expected.items():
        path = entry_file(entry, key)
        regular(path)
        if path.read_bytes() != data:
            raise ValueError(f"Changed shortcut, preserving {entry}")


def write_entry(entry, python):
    generated = []
    dirs = []
    try:
        if MAC:
            for folder in (entry, entry / "Contents", entry / "Contents/MacOS"):
                folder.mkdir(mode=0o755)
                dirs.append(folder)
        for key, data in entry_content(python).items():
            path = entry_file(entry, key)
            with path.open("xb") as f:
                generated.append(path)
                f.write(data)
            if not key or key.endswith("/Astral"):
                path.chmod(0o755)
        check_entry(entry, python)
    except BaseException:
        for f in generated:
            f.unlink(missing_ok=True)
        for folder in reversed(dirs):
            folder.rmdir()
        raise


def remove_entry(entry, python):
    check_entry(entry, python)
    for key in entry_content(python):
        entry_file(entry, key).unlink()
    if MAC:
        for folder in (entry / "Contents/MacOS", entry / "Contents", entry):
            folder.rmdir()


def current():
    entry = link_path()
    if not os.path.lexists(ROOT):
        if os.path.lexists(entry):
            raise ValueError(f"An unrelated shortcut already exists: {entry}")
        return None
    regular(ROOT, True)
    files = {p.name for p in ROOT.iterdir()}
    if files not in (MANAGED, MANAGED - {"startup.mp4"}):
        raise ValueError("Unrecognized files in the runtime directory. Keeping it untouched.")
    for name in files:
        regular(ROOT / name)
    config = json.loads((ROOT / "install.json").read_text(encoding="utf-8"))
    if (config["owner"] != OWNER or digest(ROOT / "runner.py") != config["runner_sha256"]
            or (ROOT / "input.conf").read_text(encoding="utf-8") != KEYS):
        raise ValueError("Launcher ownership or integrity check failed.")
    if "startup.mp4" in files:
        verify(ROOT / "startup.mp4", EDITIONS[config["edition"]])
    if os.path.lexists(entry):
        check_entry(entry, config["python"])
    return config


def install(args, old):
    key = args.edition or (old and old["edition"]) or "1440p120"
    player = player_path()
    target = find_target(args.target or (old and old["target"]))
    python = str(Path(sys.executable).resolve(strict=True))
    if old and old["python"] != python:
        raise ValueError("Use the existing Python interpreter for updates or remove the old launcher first.")
    entry = link_path()
    entry.parent.mkdir(parents=True, exist_ok=True)
    regular(entry.parent, True)
    values = {"owner": OWNER, "version": VERSION, "edition": key, "python": python,
              "target": target, "mpv": player, "runner_sha256": digest(SOURCE)}
    if old == values and entry.exists() and (ROOT / "startup.mp4").exists() and not args.video:
        print(f"Already installed and verified: {entry}")
        return
    with tempfile.TemporaryDirectory(prefix=".astral-stage-", dir=HOME) as folder:
        stage = Path(folder) / "new"
        backup = Path(folder) / "old"
        stage.mkdir()
        local = args.video
        if not local and old and old["edition"] == key and (ROOT / "startup.mp4").exists():
            local = ROOT / "startup.mp4"
        fetch(stage / "startup.mp4", key, local)
        shutil.copyfile(SOURCE, stage / "runner.py")
        (stage / "input.conf").write_text(KEYS, encoding="utf-8")
        (stage / "install.json").write_text(json.dumps(values), encoding="utf-8")
        if old != current():
            raise ValueError("Installation changed during download. Retry.")
        if old:
            ROOT.rename(backup)
        try:
            stage.rename(ROOT)
            try:
                if entry.exists():
                    check_entry(entry, python)
                else:
                    write_entry(entry, python)
            except BaseException:
                ROOT.rename(stage)
                raise
        except BaseException:
            if old:
                backup.rename(ROOT)
            raise
    print(f"Installed {key}. Open {entry}")


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("action", choices=("download", "install", "preview", "status", "check", "uninstall"))
    cli.add_argument("--edition", choices=tuple(EDITIONS))
    cli.add_argument("--video", type=Path, help="Local original MP4 or folder of numbered parts")
    cli.add_argument("--target", type=Path, help="Codex.app on macOS or a desktop GUI executable on Linux")
    cli.add_argument("--output", type=Path, default=Path.cwd(), help="Existing folder for download")
    args = cli.parse_args()
    if args.action == "download":
        key = args.edition or "1440p120"
        regular(args.output, True)
        print(fetch(args.output / EDITIONS[key]["name"], key, args.video))
        return 0
    if sys.platform not in ("darwin", "linux"):
        cli.error("Use Windows.ps1 for the Windows launcher.")
    state = current()
    entry = link_path()
    if args.action in ("status", "check"):
        has_movie = (ROOT / "startup.mp4").is_file()
        if args.action == "check":
            if not state or not entry.exists():
                raise ValueError("Install or restore the shortcut first.")
            if not has_movie:
                raise ValueError("Film missing. Run install to restore it.")
            executable(state["python"])
            executable(state["mpv"])
            find_target(state["target"])
        print(json.dumps({"installed": bool(state), "edition": state and state["edition"],
                          "media": has_movie, "shortcut": entry.exists()}))
    elif args.action == "uninstall":
        if state:
            if entry.exists():
                remove_entry(entry, state["python"])
            for name in MANAGED:
                (ROOT / name).unlink(missing_ok=True)
            ROOT.rmdir()
            print("Removed Codex Astral.")
        else:
            print("Not installed.")
    elif args.action == "install":
        install(args, state)
    else:
        player = player_path()
        key = args.edition or (state and state["edition"]) or "1440p120"
        if state and key == state["edition"] and not args.video and (ROOT / "startup.mp4").exists():
            return wait_for_movie(start_movie(player, ROOT))
        with tempfile.TemporaryDirectory(prefix="astral-preview-") as temp:
            p = Path(temp)
            fetch(p / "startup.mp4", key, args.video)
            (p / "input.conf").write_text(KEYS, encoding="utf-8")
            return wait_for_movie(start_movie(player, p))
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (ValueError, KeyError, RuntimeError, OSError) as exc:
        raise SystemExit(str(exc))
