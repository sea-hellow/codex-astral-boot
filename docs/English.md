# Codex Astral · Starflight VI

A silent, 72-second launch film for the Codex desktop app. Open **Codex Astral** to start Codex while the film plays. **Esc**, **Space** and **Enter** skip ahead. Your original shortcuts still work.

[中文](../README.md) · [Skill ZIP](https://github.com/sea-hellow/codex-astral-boot/releases/download/v1.0.0/codex-astral-boot.zip) · [720p120 film](https://github.com/sea-hellow/codex-astral-boot/releases/download/v1.0.0/astral-vi-720p120.mp4) · [All downloads](https://github.com/sea-hellow/codex-astral-boot/releases/tag/v1.0.0)

![The fleet, the rift and the observatory](flight.jpg)

## Install in two messages

Send this to Codex.

```text
Use $skill-installer to install codex-astral-boot from https://github.com/sea-hellow/codex-astral-boot/tree/main/skills/codex-astral-boot
```

Then send the following on your next turn.

```text
Use $codex-astral-boot to install the 1440p120 intro and verify the new shortcut. Keep my existing shortcuts.
```

The first step adds the skill. The second downloads your chosen film, checks its SHA-256 digest and creates a separate launcher. The launcher works offline without model calls, administrator access or API keys. It never edits the Codex application.

| Edition | Size | Recommended for |
| --- | ---: | --- |
| `1440p120` | 1.04 GB | Default, native 2560 × 1440 at 120 fps |
| `1440p60` | 671 MB | High resolution, lighter decoding |
| [`720p120`](https://github.com/sea-hellow/codex-astral-boot/releases/download/v1.0.0/astral-vi-720p120.mp4) | 94 MB | High refresh rate, small download |
| [`720p60`](https://github.com/sea-hellow/codex-astral-boot/releases/download/v1.0.0/astral-vi-720p60.mp4) | 73 MB | A quick test or lower-power hardware |

Each edition has the same timing. The Windows launcher aims to request activation during the first second. Actual app readiness and playback depend on your system. Some scenes have rapid motion and flashing light. Allow around 1.3 GB of free space for a fresh default install. Keep room for both films during a quality switch.

<details>
<summary>Watch a 10-second preview (3 MB, 15 fps)</summary>

![The carrier, the solar fleet and ASTRA](teaser.webp)

</details>

## Manage your launcher

Ask `$codex-astral-boot` to preview without starting the app, switch to a different edition, download a standalone MP4, restore a missing movie or uninstall the launcher. Uninstall keeps the skill available. The per-user runtime is in `.codex-astral-boot` under your home folder. Windows saves recent launch, preview and check logs there. Nothing uploads those logs.

The 1440p releases are split into numbered parts. The scripts fetch the correct set, verify each part and assemble the original movie automatically. If GitHub downloads are blocked, supply the matching original MP4 or a folder with all its numbered parts using the offline option. If verification fails, keep the current install and download fresh copies.

## Manual setup

Unzip the [skill bundle](https://github.com/sea-hellow/codex-astral-boot/releases/download/v1.0.0/codex-astral-boot.zip) and enter the directory containing `SKILL.md`. In a clone, enter `skills/codex-astral-boot`. Review the scripts first. Run only the commands you need.

### Windows 10/11 x64

Requires Windows PowerShell 5.1, .NET Framework 4.8, H.264 playback and the Codex desktop app. The installer compiles the included WPF launcher locally. It detects the packaged app by its registered application ID. Windows N editions may need the Media Feature Pack. This is the primary tested platform.

```powershell
powershell.exe -NoProfile -File .\scripts\Windows.ps1 -Action Install -Edition 1440p120
powershell.exe -NoProfile -File .\scripts\Windows.ps1 -Action Check
```

The new desktop shortcut is `Codex Astral.lnk`. For a standalone GUI, pass `-Target` followed by its full path to Codex.exe. Use `-VideoPath` for offline media. To switch quality, repeat Install with another edition. Use `-Action Preview`, `-Action Status`, `-Action Download -OutputDirectory .` or `-Action Uninstall` as needed. Respect local execution policy. The installer preserves conflicting or changed files.

### macOS and Linux

Experimental adapters require Python 3.9+ and mpv. They have isolated tests only. Native playback on these systems has yet to be verified. macOS creates a Desktop app wrapper. Linux adds an application menu entry and requires a trusted, locally installed desktop GUI, not the terminal CLI.

```sh
# macOS
python3 -B scripts/portable.py install --edition 1440p120
# Linux, with your GUI path
python3 -B scripts/portable.py install --edition 720p60 --target "/absolute/path/to/gui"
# Inspection and removal
python3 -B scripts/portable.py check
python3 -B scripts/portable.py uninstall
```

Use `--video` for offline media. Any platform with Python 3.9+ can use `python3 -B scripts/portable.py download --edition 1440p120 --output .` to save the film with no third-party packages.

## Project notes

An independent community project. GPT-6.3 ASTRA and the model designations are fictional. No affiliation with OpenAI or the imagery providers. The Orion image is credited to NASA, ESA, M. Robberto (Space Telescope Science Institute/ESA) and the Hubble Space Telescope Orion Treasury Project Team. The cloud texture is by Solar System Scope. Both are used under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) with reprojection, color and lighting changes.

[Credits and sources](../skills/codex-astral-boot/CREDITS.md) · [Usage](../skills/codex-astral-boot/USAGE.md) · [Release manifest](../skills/codex-astral-boot/assets/media.json)
