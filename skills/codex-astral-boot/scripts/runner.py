"""Offline macOS/Linux runtime. The launcher never fetches code or video."""
from pathlib import Path
import json
import subprocess
import sys

ROOT = Path(__file__).resolve().parent
KEYS = "ESC quit\nSPACE quit\nENTER quit\nMBTN_LEFT quit\nCLOSE_WIN quit\n"


def start_movie(player, folder):
    film = folder / "startup.mp4"
    if not film.is_file():
        raise FileNotFoundError(film)
    return subprocess.Popen([
        player, "--no-config", "--load-scripts=no", "--fullscreen", "--ontop",
        "--no-audio", "--no-terminal", "--no-osc", "--no-input-default-bindings",
        "--input-conf=" + str(folder / "input.conf"), "--osd-level=0", "--", str(film)
    ], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def wait_for_movie(proc):
    try:
        return proc.wait(timeout=85)
    except subprocess.TimeoutExpired:
        proc.terminate()
        try:
            proc.wait(timeout=3)
        except subprocess.TimeoutExpired:
            proc.kill()
            proc.wait()
        return 1


def launch(config, folder, mac):
    target = config["target"]
    player = None
    try:
        player = start_movie(config["mpv"], folder)
    except OSError:
        pass  # Open the app even if the user removed mpv or the film.
    command = ["/usr/bin/open", "-g", target] if mac and player else (
        ["/usr/bin/open", target] if mac else [target])
    try:
        subprocess.Popen(command, start_new_session=True, stdin=subprocess.DEVNULL,
                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    except OSError:
        if player:
            player.terminate()
            wait_for_movie(player)
        raise
    if player:
        wait_for_movie(player)
        if mac:
            subprocess.Popen(["/usr/bin/open", target])
    return 0


if __name__ == "__main__":
    if sys.platform not in ("darwin", "linux"):
        raise SystemExit("Use Windows.ps1 on Windows.")
    settings = json.loads((ROOT / "install.json").read_text(encoding="utf-8"))
    raise SystemExit(launch(settings, ROOT, sys.platform == "darwin"))
