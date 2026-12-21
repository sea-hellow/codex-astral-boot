---
name: codex-astral-boot
description: Install, preview, download, switch quality, verify or remove the 72-second Astral VI cinematic intro for Codex Desktop. Use for Codex Astral, 星轨Ⅵ, 巨舰, 龙娘开场, or a 60/120 fps Codex launch animation. Creates a separate launcher.
---

# Codex Astral

Run the bundled scripts from this skill's own directory. Resolve it from the loaded SKILL.md location. A cloned repository has the same directory at `skills/codex-astral-boot`. Explain results in the user's language.

## Choose the requested action

- Installing the skill makes the commands available. Create the separate **Codex Astral** launcher only for an install, enable, or switch request. The original app, existing shortcuts, startup settings and pinned icons stay unchanged.
- Preview uses a temporary player or an installed copy without activating Codex. A film-only request uses Download. Status checks ownership and hashes. Check additionally tests the installed entry. Neither action needs a visible launch.
- The silent film is 72 seconds. The four editions are `1440p120` (1.04 GB, default), `1440p60` (671 MB), `720p120` (94 MB) and `720p60` (73 MB). Prefer the user's requested edition. With no edition on reinstall the existing choice is preserved. Mention the size before a large transfer. Offer 720p60 for a small download.
- First use downloads just the chosen film from this repository's GitHub Release. The scripts assemble numbered 1440p parts and verify SHA-256 before installing. For offline use pass the original matching MP4 or a directory containing all its numbered parts. Do not bypass a mismatch. Resolve an interrupted download by rerunning once or using the verified local files.
- Playback starts the desktop app in parallel. The Windows launcher's goal is to request activation within the first second. Existing windows are reused when recognized. Esc, Space and Enter skip. The film plays offline after installation.

## Windows

Use 64-bit Windows PowerShell 5.1 and the bundled `scripts/Windows.ps1`. It builds the supplied C# WPF source locally with .NET Framework. Windows Store discovery checks the registered Codex application identifier even when its display name is ChatGPT. A standalone GUI installation may be specified with `-Target` and the absolute path of the user's desktop Codex.exe. Never select the terminal CLI.

```powershell
powershell.exe -NoProfile -NonInteractive -File .\scripts\Windows.ps1 -Action Status
powershell.exe -NoProfile -NonInteractive -File .\scripts\Windows.ps1 -Action Install -Edition 1440p120
powershell.exe -NoProfile -NonInteractive -File .\scripts\Windows.ps1 -Action Check
```

Choose one relevant operation at a time. Use `Install` again to switch quality, `Preview` to watch only, `Download -OutputDirectory` with an existing output directory to save an MP4, or `Uninstall` to remove this launcher. The offline flag is `-VideoPath`. A preview opens a full-screen player. Keep helper consoles hidden. The managed entry is `Codex Astral.lnk` on the current user's desktop. Its runtime is the user's `.codex-astral-boot` folder.

## macOS and Linux

These optional adapters require Python 3.9+ and mpv. They have isolated tests, with no physical macOS or Linux playback validation. Use `python3 -B scripts/portable.py` with one of the operations below. Download alone uses Python's standard library on any OS.

```sh
python3 -B scripts/portable.py install --edition 1440p120
python3 -B scripts/portable.py check
python3 -B scripts/portable.py preview --edition 720p60
python3 -B scripts/portable.py download --edition 720p120 --output .
```

The macOS adapter locates Codex.app or accepts `--target` with an app bundle. It creates a desktop app wrapper. Linux needs `--target` with the user's existing desktop GUI executable and adds an applications menu entry. Confirm the user's intended GUI if ambiguous. Use `--video` for offline files, `status` for inspection and `uninstall` for removal. Do not install unrelated dependencies without the user's authorization.

## Finish

Run Check after setup or a switch. If the user's request is only to preview, download or inspect, avoid changing any existing launcher. If an entry conflicts with unrelated files, preserve it and report the collision. Do not close a running app to simulate a cold start. Distinguish source frame rate from observed playback. On Windows, local timing logs under the runtime's `logs` folder can confirm dispatch and handoff after a real launch. Do not publish those logs.

For attribution and redistribution questions consult [CREDITS.md](CREDITS.md) and [USAGE.md](USAGE.md). ASTRA and the identifiers in the film are fictional. This is an independent community launcher.
