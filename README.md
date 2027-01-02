<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/zen-logo-white.png">
    <img src="docs/images/zen-logo.png" alt="Zen Recomp" width="120">
  </picture>
</p>

<h1 align="center">Need for Speed: Most Wanted U — Zen Recomp</h1>

<p align="center">
  <strong>Native Apple Silicon static recompilation of <em>Need for Speed: Most Wanted U</em> (2012) for macOS.</strong>
</p>

<p align="center">
  <a href="https://github.com/Zen-recomp/Need.for.Speed.Most.Wanted.U-Zen/releases/latest">
    <img src="https://img.shields.io/github/v/release/Zen-recomp/Need.for.Speed.Most.Wanted.U-Zen?label=release&color=00c2d1" alt="Latest Release">
  </a>
  <img src="https://img.shields.io/badge/platform-macOS%20Apple%20Silicon-black?logo=apple" alt="macOS Apple Silicon">
  <img src="https://img.shields.io/badge/renderer-Metal%20%2B%20MetalFX-blue" alt="Metal + MetalFX">
  <img src="https://img.shields.io/badge/license-MIT-green" alt="MIT License">
  <a href="https://buymeacoffee.com/zenrecomp">
    <img src="https://img.shields.io/badge/Buy%20Me%20a%20Coffee-support-FFDD00?logo=buymeacoffee&logoColor=black" alt="Buy Me a Coffee">
  </a>
</p>

<p align="center">
  <a href="https://recomplauncher.com/game/need-for-speed-most-wanted-u-zen"><picture><source media="(prefers-color-scheme: dark)" srcset="https://recomplauncher.com/assets/press/launcher/badge-light.svg"><img alt="Get it on RecompLauncher" src="https://recomplauncher.com/assets/press/launcher/badge-dark.svg" height="48"></picture></a>
</p>

**Need.for.Speed.Most.Wanted.U-Zen** statically recompiles the Wii U game's PowerPC binary into native ARM64 C++ for Apple Silicon Macs — **no emulator, no Rosetta, no Wine, and no virtual machine**. Cafe OS services are reimplemented natively, graphics run through a built-in **Metal** renderer, and the entire open world runs at a **native 60 fps** with a dedicated SwiftUI launcher.

> [!IMPORTANT]
> **This repository contains no copyrighted game files, code, assets, or keys.** You build the port locally on your own Mac from your own legally obtained copy of *Need for Speed: Most Wanted U* (2012, Wii U). Built binaries and generated code must never be redistributed.

Looking for the **iPadOS** port (Beta v1 — MetalFX Frame Gen 60, no JIT, free sideload)? See **[Need.for.Speed.Most.Wanted.U-Zen-iPad](https://github.com/Zen-recomp/Need.for.Speed.Most.Wanted.U-Zen-iPad)**.

---

## Table of Contents

- [Features](#features)
- [Quick start](#quick-start)
- [What you need](#what-you-need)
- [Getting your game file](#getting-your-game-file)
- [What stays on your Mac](#what-stays-on-your-mac)
- [Updating](#updating)
- [Known limitations](#known-limitations)
- [Build it by hand](#build-it-by-hand)
- [How it works](#how-it-works)
- [Rules for forks and downstream releases](#rules-for-forks-and-downstream-releases)
- [Credits](#credits)
- [License and legal](#license-and-legal)

---

## Features

| Category | What's Included |
|---|---|
| **Native Apple Silicon** | Ahead-of-time static recompilation to native ARM64 with direct calls, lean floating-point math, and profile-guided optimization (PGO). |
| **Native 60 FPS** | Full 60 Hz game simulation and rendering with real game frames and VSync — no frame-generation flicker. Tested holding 1080p 60 even on a base 8 GB M1 MacBook Air. Experimental **30 fps**, **Smooth 60**, and **60 + Frame Gen 120** (for 120 Hz displays) modes are available under **Advanced graphics**. |
| **Built-In Metal Renderer** | Direct Wii U GX2/Latte → Metal rendering with **MetalFX** upscaling, **FXAA**, **RCAS sharpening**, cached shaders, and optional Metal performance HUD. |
| **Smart Hardware & Display Presets** | Auto-configures on first launch: **1080p 60** on base M-series chips, **1440p 60** on Pro, and **4K 60** on Max/Ultra. Automatically fits your display: native **16:10** (including below-notch MacBooks), **16:9**, and **21:9 / 32:9 ultrawide** (Hor+ with unstretched HUD). |
| **Controllers & Keyboard** | Full support for Xbox, PlayStation (DualShock 4, DualSense), and macOS-compatible controllers with **analog throttle & brake**, selectable Xbox/PlayStation or Wii U button prompts/layouts, keyboard controls, and full remapping. Quit the game: hold View / Share and Menu / Options for 2 seconds, or press Cmd+Q. The mouse pointer hides by itself when you do not move it. |
| **Audio** | Stereo PCM (default), 5.1 PCM, and experimental **Dolby Digital 5.1** over HDMI for TVs and soundbars. |
| **SwiftUI Launcher & Saves** | Native macOS app with **Game Mode** support, per-setting presets, built-in **Save Manager** (backup, restore, open backups, start a new game), and a privacy-scrubbed crash reporter. |

---

## Quick start

**You need your game as a `.wua` file.** Have a `.wux` and a key instead? Convert them first:
see [Getting your game file](#getting-your-game-file).

1. Open **Terminal** (`Cmd+Space`, type `Terminal`, press Return), paste this line and press Return:

   ```sh
   curl -fsSL https://raw.githubusercontent.com/Zen-recomp/Need.for.Speed.Most.Wanted.U-Zen/main/quick-install.sh | bash
   ```

   It installs Apple's Command Line Tools and [Homebrew](https://brew.sh) if they are missing (both
   ask you first; Homebrew asks for your Mac password), downloads this project to
   `~/Need.for.Speed.Most.Wanted.U-Zen`, and opens the **Zen Installer**.

   Add the path to your game at the end and the installer opens with it already picked:

   ```sh
   curl -fsSL https://raw.githubusercontent.com/Zen-recomp/Need.for.Speed.Most.Wanted.U-Zen/main/quick-install.sh | bash -s -- ~/Downloads/nfsmwu.wua
   ```

   <details><summary>With RecompLauncher</summary>

   Pick your `.wua` in [RecompLauncher](https://recomplauncher.com/game/need-for-speed-most-wanted-u-zen). It builds the game on your Mac, starts it and brings new versions.
   </details>

   <details><summary>Without Terminal</summary>

   Download this repository (**Code → Download ZIP**, then unzip it) and double-click
   **Install.command**. The first time, macOS may refuse it: right-click it, choose **Open**, then
   **Open** again. It builds the Zen Installer from the source in that folder and opens it.
   </details>

2. In Zen Installer:
   - **This Mac:** everything should be ticked. If Homebrew is missing, click **Copy command**,
     paste it in the Terminal window that opens, press Return, then come back and click
     **Check again**.
   - **Your game:** click **Choose…** (or drop it on the window) and pick your `.wua` file or your
     extracted game folder.
   - Click **Build NFS Most Wanted**. It takes about 15 to 90 minutes on an M1 with 8 GB (most of it
     downloads and compiling), less on newer Macs. Keep the Mac plugged in; it does not sleep while the build runs.
3. When it says Done, click **Open Game**. **NFS Most Wanted** is now in `~/Applications`
   (or the folder you chose). Pick your settings in the launcher and click **Play**.

Keep the downloaded folder where it is: the app runs the game from it. To update, click
**Check for updates** in the launcher or run the same line again.

If the build stops, the installer shows why; the whole log is in `~/Library/Logs/Zen Installer.log`.
Please attach it when you open an issue.

---

## What you need

- **A Mac with Apple silicon** (M1 or newer), macOS 13 or newer, about 8 GB free.
- **Apple's Command Line Tools** and **[Homebrew](https://brew.sh)** (the one-line install puts them in if missing).
- **Your own Need for Speed: Most Wanted U (2012, Wii U) as a `.wua` file.** The installer takes a `.wua`
  (or a decrypted Dumpling folder with `code`, `content` and `meta`). It does **not** take `.wux`,
  `.wud`, NUS files or key files: convert those to `.wua` first, see
  [Getting your game file](#getting-your-game-file). The tested version:

  | | |
  |---|---|
  | Release | USA, `WUP-P-ANSE`, title `00050000-10128800` |
  | Version | the base game (v0), no update |
  | `code/Hawaii.rpx` SHA-256 | `074e1eef1bc4b3f064a249a2918daa6ea120c43e41aa7b0a3f52620c650dc785` |

  Other releases and updates are untested: the build warns, goes on, and may not work.

The build itself installs free tools with Homebrew: cmake, ninja, SDL3, zstd and the graphics libraries
(Vulkan headers and loader, MoltenVK, shaderc; about 50 MB), and builds
[SPIRV-Cross](https://github.com/KhronosGroup/SPIRV-Cross), which the Metal renderer uses for shaders, at a
pinned release (about a minute).

---

## Getting your game file

> [!IMPORTANT]
> **The installer needs a `.wua` file.** A `.wua` is already decrypted, so it needs no keys.
> If you have a `.wux` or `.wud` disc image and a key file, convert them to `.wua` in Cemu first
> (below). The installer cannot open `.wux`, `.wud`, NUS files or keys.

You need a copy you made yourself from a game you own. This project never links to downloads.

**Already have a `.wua`?** You're done: pick it in the Zen Installer.

**Have a `.wux` (or `.wud`) and a key file?** Turn them into a `.wua` with
[Cemu](https://cemu.info) (free, for Mac, Windows and Linux). It only has to be done once:

1. Install and open Cemu.
2. **Add your key.** Open Cemu's `keys.txt` (on a Mac in `~/Library/Application Support/Cemu/`,
   on Windows in Cemu's folder) and paste your key on a line of its own: 32 letters and numbers.
   If your key file shows unreadable characters instead, get the text form in Terminal with
   `xxd -p game.key`.
3. **Add your game.** Put the `.wux` in a folder, then in Cemu go to **Options → General settings →
   Game paths**, add that folder and close the settings. The game appears in Cemu's list.
4. **Convert it.** Open **Tools → Title Manager**, right-click Need for Speed: Most Wanted U and
   choose **Convert to compressed Wii U archive (.wua)**. Save the file, for example as
   `~/Downloads/nfsmwu.wua`.
5. Pick that `.wua` in the Zen Installer, or put it at the end of the install line:
   `... quick-install.sh | bash -s -- ~/Downloads/nfsmwu.wua`

After that the `.wux` and the key are no longer needed for this port.

**Game already installed in Cemu?** Do step 4 only.

**Dumping it from your own Wii U?** [Dumpling](https://github.com/emiyl/dumpling) saves the game
decrypted, as a folder with `code`, `content` and `meta`. The installer takes that folder as it is,
or convert it to `.wua` in Cemu as above.

---

## What stays on your Mac

**Needed to play** (keep these):

| What | Where |
|---|---|
| The app | `~/Applications/NFS Most Wanted.app` (or where you put it), bundling its required runtime libraries |
| Project folder | `~/Need.for.Speed.Most.Wanted.U-Zen` — holds your saves (`game_wiiu/save`), settings, and the compiled game (inside `tools/wiiu`) |
| Your game file | The `.wua` or decrypted folder you selected (read by the game on launch) |

**Temporary build files** (automatically cleaned up by Zen Installer when the build finishes, ~750 MB):
- Intermediate translated C++ and build objects (~600 MB)
- Build-only Homebrew packages installed by the installer (~150 MB; pre-existing tools are left alone)

To clean manually: run `mac/cleanup_build.sh --all` (or omit `--all` to remove build artifacts only).

---

## Updating

Use **Check for updates** in the launcher or re-run the install command from [Quick start](#quick-start) to update in place while keeping your saves and controls.

<details><summary>Clean reinstall (keeping your save)</summary>

1. In the launcher, open **Saves** and click **Back up now** (saved to `~/Documents/NFS Most Wanted Saves`).
2. Delete `~/Need.for.Speed.Most.Wanted.U-Zen` and `NFS Most Wanted.app`.
3. Run the install command from [Quick start](#quick-start).
4. In the new launcher, open **Saves → Restore a backup…** and choose your backup.
</details>

---

## Known limitations

- **Apple Silicon only:** Requires an M1 or newer Mac running macOS 13+. Intel Macs are not supported.
- **Offline single-player only:** Online multiplayer, Autolog, and network features are disabled.
- **TV view only:** The Wii U GamePad second screen (map / co-driver) is not rendered.
- **Supported game version:** Tested with the **USA base game (v0)**. `.wua` archives containing update v32 automatically run the base game. Europe and Japan releases are untested.
- **First-run shader compilation:** New visual effects may cause a brief hitch the first time they appear; shaders are cached to disk so subsequent runs are smooth.
- **Rare multi-core PM4 crash:** An intermittent `"PM4 packet ... runs past the end"` crash can occur on some runs. If you encounter it, switch **Advanced → Game CPU threads → One core (most stable)** and consider submitting the privacy-scrubbed crash report from the launcher.
- **Experimental options:** Dolby Digital 5.1 over HDMI, 21:9/32:9 ultrawide, Smooth 60, and 60 + Frame Gen 120 are marked experimental.
- **Local ad-hoc signing:** Because the app is compiled on your own Mac, it is not Apple-notarized; macOS may prompt once when opening `Install.command`.

---

## Build it by hand

For development, or if you prefer the Terminal:

```sh
mac/setup_wiiu.sh /path/to/your/game.wua     # or the extracted folder; about 45-90 min on an M1
mac/launcher/build.sh                        # makes ~/Applications/NFS Most Wanted.app
mac/run_wiiu.sh                              # or play straight from the Terminal
```

`setup_wiiu.sh` skips steps already done, so running it again is quick. Everything made from your
game (`game_wiiu/` and the build folder in `tools/wiiu/`) is git-ignored: never commit it. `mac/cleanup_build.sh --all`
removes the build files and tools afterwards (then play from the app, which carries its own libraries).

---

## How it works

- **Static Recompilation & Runtime:** `mac/setup_wiiu.sh` builds the pinned [nfs-mw-u-runtime](https://github.com/Zen-recomp/nfs-mw-u-runtime) fork of [Golden-Fist-Launcher](https://github.com/Petexy/Golden-Fist-Launcher) (`tools/wiiu/runtime_commit.txt`), translates `code/Hawaii.rpx` from PowerPC into C++, and compiles it natively for ARM64.
- **Native Subsystems:** Reimplements Cafe OS, GX2, audio, H.264 video ([h264bsd](https://github.com/oneam/h264bsd)), controller/analog input, widescreen camera hooks, and a direct **Metal** renderer (translating Latte shaders via SPIR-V and [SPIRV-Cross](https://github.com/KhronosGroup/SPIRV-Cross)) with MetalFX upscaling and frame interpolation.
- **macOS App & Tooling:** `mac/launcher/` provides the SwiftUI launcher, `mac/run_wiiu.sh` configures runtime presets, and `tools/installer/` builds the Zen Installer app.

---

## Rules for forks and downstream releases

This project distributes **only** original runtime code, launcher, installer, and build scripts — never Electronic Arts' or Nintendo's work. Every player builds locally from their own copy. Forks, mirrors, and downstream releases must follow the same rules.

**Never distribute any of these:**

| Content | Reason |
|---|---|
| Game files: `.wua`, `.wud`, `.wux`, NUS files, extracted folders, `Hawaii.rpx`, title keys, `keys.txt` | Copyrighted game files and console keys |
| Extracted assets: models, textures, audio, video, text | Copyrighted game data |
| **Generated C++** (`game_wiiu/gen/`) | Mechanical translation of copyrighted game code |
| **Compiled binaries** (the built `NFS Most Wanted.app`) | Compiled game code |
| Shader/pipeline caches, saves, memory dumps, GPU captures, or logs containing game memory | Game data |

If you find game content in this repository or a fork, please open an issue (without attaching the content) so it can be removed immediately.

---

## Credits

- **[Golden-Fist-Launcher](https://github.com/Petexy/Golden-Fist-Launcher)** by Petexy / Linexy (MIT) — Wii U static recompiler and runtime foundation.
- **[h264bsd](https://github.com/oneam/h264bsd)** (Apache 2.0) — H.264 decoding for in-game movies.
- **[Aften](https://aften.sourceforge.net)** (LGPL 2.1) — Dolby Digital 5.1 encoder (`tools/wiiu/aften`).
- **[SPIRV-Cross](https://github.com/KhronosGroup/SPIRV-Cross)** (Apache 2.0), **shaderc**, **[SDL3](https://github.com/libsdl-org/SDL)**, and **[MoltenVK](https://github.com/KhronosGroup/MoltenVK)**.
- **[Cemu](https://cemu.info)** and **[Dumpling](https://github.com/emiyl/dumpling)** — tools for dumping and converting your own Wii U copy.
- Inspiration from community static recompilation projects including **[BOTWRecomp](https://github.com/vasist15-source/BOTWRecomp)** and **[Liberty Pro Max](https://github.com/Awis13/liberty-pro-max)**.

---

## License and legal

This project's own code is licensed under the **MIT License** ([`LICENSE`](LICENSE)). Third-party libraries retain their respective licenses (see `LICENSES/` and `tools/wiiu/aften/COPYING`).

No Electronic Arts or Nintendo code, data, or keys are included in this repository.

*Need for Speed* and *Need for Speed: Most Wanted* are trademarks of Electronic Arts Inc. *Wii U* is a trademark of Nintendo. This project is not affiliated with or endorsed by Electronic Arts, Criterion Games, Nintendo, or Apple.

**Rights holders:** To request removal of any material, please open an issue — it will be taken down promptly and without dispute.

<sub>Made with help from Claude Code, Codex (GPT), and Gemini Neon (Antigravity).</sub>
