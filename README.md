# Codex Astral · 星轨Ⅵ

**给 Codex 桌面版加一段 72 秒的星际开场。** 双击独立的「Codex Astral」入口，影片播放时同步唤起应用。随时按 **Esc、空格或回车** 跳过。原来的入口照常使用。

[English](docs/English.md) · [安装 Skill](#安装-skill) · [下载离线包](https://github.com/sea-hellow/codex-astral-boot/releases/download/v1.0.0/codex-astral-boot.zip) · [720p 120 帧影片](https://github.com/sea-hellow/codex-astral-boot/releases/download/v1.0.0/astral-vi-720p120.mp4) · [全部版本](https://github.com/sea-hellow/codex-astral-boot/releases/tag/v1.0.0)

![星轨Ⅵ · ASTRA 金色龙角与紫瞳](docs/astra.jpg)

从母舰上层甲板掠过，看整个编队穿过日冕。代码在星云里汇成龙首，三道爪光撕开空间，镜头落向草地上的石字。

<details>
<summary>播放 10 秒动态预览（约 3 MB，15 帧缩略图，含明暗变化）</summary>

![母舰、日冕、龙首与观测台的片段](docs/teaser.webp)

</details>

## 安装 Skill

在 Codex 中发送第一条消息。

```text
请使用 $skill-installer 从 https://github.com/sea-hellow/codex-astral-boot/tree/main/skills/codex-astral-boot 安装 codex-astral-boot。
```

安装后在下一轮发送下列消息，即可创建独立入口。

```text
使用 $codex-astral-boot 安装星轨Ⅵ 1440p120 开场并检查入口，保留原来的快捷方式。
```

安装 Skill 只会添加工具。第一次启用时才下载所选的影片。Windows 播放器使用本机的 .NET Framework 编译，播放时无需联网、模型调用或 API 密钥。无需管理员权限。

| 画质 | 帧率 | 下载量 | 用途 |
| --- | ---: | ---: | --- |
| `1440p120` | 120 | 1.04 GB | 默认，2560 × 1440 原生渲染，8,640 帧 |
| `1440p60` | 60 | 671 MB | 1440p 显示器，降低解码负担 |
| [`720p120`](https://github.com/sea-hellow/codex-astral-boot/releases/download/v1.0.0/astral-vi-720p120.mp4) | 120 | 94 MB | 高帧率轻量版 |
| [`720p60`](https://github.com/sea-hellow/codex-astral-boot/releases/download/v1.0.0/astral-vi-720p60.mp4) | 60 | 73 MB | 小体积试用 |

四版均为静音 H.264，时长与镜头节奏相同。两份高清片按编号存放在 Releases，安装器会自动合并并验证分段和整片的 SHA-256。无需手动拼接或下载所有画质。预留约 1.3 GB 空间可安装默认版，切换时需要同时容纳旧版与新版。

## 使用示例

| 想做什么 | 直接发给 Codex |
| --- | --- |
| 只看预览 | 使用 `$codex-astral-boot` 预览 720p60，不启动应用，不创建入口。 |
| 切换帧率 | 使用 `$codex-astral-boot` 切换到 1440p60 并验证。 |
| 保存 MP4 | 使用 `$codex-astral-boot` 将 1440p120 主片下载到当前目录。 |
| 修复 | 使用 `$codex-astral-boot` 补回误删的影片并检查安装。 |
| 撤销 | 使用 `$codex-astral-boot` 卸载独立入口与影片，保留 Codex。 |

![甲板、编队、破界和欢迎镜头](docs/flight.jpg)

## 系统要求

- **Windows 10 / 11 x64** 是主要测试平台。需要桌面版 Codex、Windows PowerShell 5.1、.NET Framework 4.8 和 H.264 播放组件。自动识别商店版 Codex。Windows N 系统可能需要 Media Feature Pack。启动器尽量在第一秒内请求唤起应用。窗口出现和实际可操作时间取决于本机负载。
- **macOS / Linux** 提供实验性入口，需要 Python 3.9+ 和 mpv。macOS 使用本机 Codex.app。Linux 需自行提供可信的桌面图形程序路径，终端 CLI 不适用。两个适配器仅做过隔离测试，尚未在相应系统上实机播放。
- 完整影片含快速移动、亮光和闪烁。屏幕刷新率、显卡负载和视频解码能力都会影响实际显示。笔记本或解码吃紧时可先选 720p60。

## 不使用 Skill 安装器

下载[独立 ZIP](https://github.com/sea-hellow/codex-astral-boot/releases/download/v1.0.0/codex-astral-boot.zip)并解压，进入含有 `SKILL.md` 的 `codex-astral-boot` 目录。克隆仓库时请进入 `skills/codex-astral-boot`。先阅读脚本，只运行需要的命令。若脚本被系统策略阻止，请遵守本机的安全策略。

```powershell
# Windows    安装、检查、切换画质、卸载
powershell.exe -NoProfile -File .\scripts\Windows.ps1 -Action Install -Edition 1440p120
powershell.exe -NoProfile -File .\scripts\Windows.ps1 -Action Check
powershell.exe -NoProfile -File .\scripts\Windows.ps1 -Action Install -Edition 720p60
powershell.exe -NoProfile -File .\scripts\Windows.ps1 -Action Uninstall
```

Windows 也支持 `-Action Preview` 和 `-Action Download -OutputDirectory .`。独立安装的 GUI 可用 `-Target` 指向实际的 `Codex.exe`。已下载影片可用 `-VideoPath` 指向所选画质的原始 MP4 或全部编号文件所在目录。Windows 入口为桌面上的 `Codex Astral.lnk`。快捷方式、应用文件或电影被替换时，安装器会保护现场，不会强行覆盖。

```sh
# macOS
python3 -B scripts/portable.py install --edition 1440p120
# Linux，替换为真实图形程序路径
python3 -B scripts/portable.py install --edition 720p60 --target "/absolute/path/to/gui"
# 检查或移除
python3 -B scripts/portable.py check
python3 -B scripts/portable.py uninstall
```

便携脚本用 `--video` 指定离线片源。任何系统都能用 `python3 -B scripts/portable.py download --edition 1440p120 --output .` 单独下载影片。下载只需 Python 标准库。

## 本地文件与署名

运行文件放在当前用户主目录的 `.codex-astral-boot` 下。Windows 只在本机保存最近一次启动、预览和检查的诊断记录。安装器不上传日志，不修改应用文件、系统启动项或原始入口。卸载入口后，Skill 仍可用于重新安装。

本项目由社区独立制作，与 OpenAI 及天文素材提供方无隶属关系。片中 GPT-6.3 ASTRA 和其他型号均为虚构设定。所有人都可免费下载安装和播放。

[素材来源和署名](skills/codex-astral-boot/CREDITS.md) · [使用范围](skills/codex-astral-boot/USAGE.md) · [校验值](skills/codex-astral-boot/assets/media.json)

猎户座星云影像由 NASA、ESA、M. Robberto (Space Telescope Science Institute/ESA) 和 Hubble Space Telescope Orion Treasury Project Team 提供，地球云图来自 Solar System Scope。两者均按 [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) 使用，影片做了重投影、裁切、调色及光照处理。
