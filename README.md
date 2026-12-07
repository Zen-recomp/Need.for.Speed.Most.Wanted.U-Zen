# Need.for.Speed.Most.Wanted.U-Zen

**Zen Recomp: Need for Speed: Most Wanted U (2012, Wii U) running natively on Apple silicon Macs.**

The game's own PowerPC code is statically recompiled to C++ and built for your Mac: no emulator,
no Wine, no virtual machine. Cafe OS is reimplemented natively, the GPU goes through Vulkan on
MoltenVK (Metal), with MetalFX upscaling, and a launcher holds all of the port's options.

> **This repository contains no part of the game.** You build it on your own Mac from your own
> copy of Need for Speed: Most Wanted U. Nothing it builds is meant to be shared.

**Beta.** It boots, races, saves and plays the open world at the game's own 30 fps. It was made and
tested on one Mac only, an M1 MacBook Air with 8 GB (see [Limitations](#limitations)). Expect rough
edges, and please report what you find in the issues.

- [Quick start](#quick-start)
- [What you need](#what-you-need)
- [What stays on your Mac](#what-stays-on-your-mac)
- [Getting your game file](#getting-your-game-file)
- [What you get](#what-you-get)
- [Limitations](#limitations)
- [Help wanted: more powerful Macs](#help-wanted-more-powerful-macs)
- [Build it by hand](#build-it-by-hand)
- [How it works](#how-it-works)
- [Keeping it clean: rules for forks and downstream releases](#keeping-it-clean-rules-for-forks-and-downstream-releases)
- [Credits](#credits)
- [License and legal](#license-and-legal)

## Quick start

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
   - Click **Build NFS Most Wanted**. It takes 45 to 90 minutes on an M1 with 8 GB, less on newer
     Macs. Keep the Mac plugged in; it does not sleep while the build runs.
3. When it says Done, click **Open Game**. **NFS Most Wanted** is now in `~/Applications`
   (or the folder you chose). Pick your settings in the launcher and click **Play**.

Keep the downloaded folder where it is: the app runs the game from it. To update, run the same line
again.

If the build stops, the installer shows why; the whole log is in `~/Library/Logs/Zen Installer.log`.
Please attach it when you open an issue.

## What you need

- **A Mac with Apple silicon** (M1 or newer), macOS 13 or newer, about 8 GB free.
- **Apple's Command Line Tools** and **[Homebrew](https://brew.sh)** (the one-line install puts them in if missing).
- **Your own Need for Speed: Most Wanted U**, as a **`.wua`** file or as an **extracted folder**
  (with `code`, `content` and `meta`). The tested version:

  | | |
  |---|---|
  | Release | USA, `WUP-P-ANSE`, title `00050000-10128800` |
  | Version | the base game (v0), no update |
  | `code/Hawaii.rpx` SHA-256 | `074e1eef1bc4b3f064a249a2918daa6ea120c43e41aa7b0a3f52620c650dc785` |

  Other releases and updates are untested: the build warns, goes on, and may not work.

The build itself downloads free tools: the LunarG Vulkan SDK (MoltenVK, about 2.6 GB installed,
its licences are accepted by building) and, with Homebrew, cmake, ninja, SDL3 and zstd.

## What stays on your Mac

**Needed to play** (keep these):

| What | Where |
|---|---|
| The app | `~/Applications/NFS Most Wanted.app` (or where you put it). It carries the libraries the game needs: the Vulkan loader, MoltenVK (Vulkan on Metal), shaderc and SDL3 |
| This folder | where you downloaded it: your saves (`game_wiiu/save`), settings and the game program (`tools/wiiu/tekken/build-mac/ttt2`) |
| Your game file | the `.wua` or folder you chose: the game reads it every time it starts |

**Only needed to build.** The installer removes these by itself when the build is done, about 3.5 GB
(only what it installed: tools you had before are left alone):

| What | Size |
|---|---|
| Build files: the translated C++ and the compiler's files | about 600 MB |
| Homebrew's cmake, ninja, pkgconf, zstd and sdl3 | about 100 MB |
| The Vulkan SDK in `~/VulkanSDK` | about 2.6 GB |

To do the same by hand: `mac/cleanup_build.sh --all` (or without `--all` for the build files only).
Apple's Command Line Tools and Homebrew itself stay: other apps often use them.
To build again later (a new version, or after cleaning), run the installer again: it puts back
whatever is missing.

## Getting your game file

You need a copy you made yourself from a game you own. This project never links to downloads.

- **From your Wii U console:** dump the disc or the installed game with
  [Dumpling](https://github.com/emiyl/dumpling) on your own Wii U. That gives a folder with `code`,
  `content` and `meta`, which the installer takes as it is.
- **From Cemu:** if the game is installed in Cemu, use **Tools → Title Manager**, right-click the
  game and **Convert to compressed Wii U archive (.wua)**.
- **Encrypted dumps** (`.wud`, `.wux`, or NUS files with a title key): these need your console's
  keys, which this project cannot include. Open them in Cemu with your own `keys.txt` and convert
  them to `.wua` as above. A `.wua` needs no keys.

## What you get

| | |
|---|---|
| **App** | NFS Most Wanted.app in Applications, with a one-page launcher: settings, controls, saves, **Play**. Runs in macOS Game Mode |
| **Frame rate** | the game's own 30 fps (recommended); a 60 fps mode is in the launcher, marked experimental |
| **Picture** | render at 360p to 1080p, upscaled by MetalFX to your screen; 16:9 with thin bars, true 16:10 widescreen, zoom or stretch; output resolution; FXAA and sharpening |
| **Heat** | presets from **Cool & quiet** to **Quality**; the default keeps the fanless MacBook Air steady |
| **Controls** | Xbox, PlayStation (DualShock 4, DualSense) and other controllers macOS supports, with Xbox/PlayStation or Wii U button layout and analog throttle and brake; keyboard; both remappable |
| **Sound** | stereo (default) or 5.1 PCM; **Dolby Digital 5.1 (experimental)** for a TV or soundbar over HDMI |
| **Saves** | the launcher's **Saves** menu: back up, restore a backup, show backups, start a **new game** (the game itself has no way to wipe its progress). Backups go to `~/Documents/NFS Most Wanted Saves` |
| **Extras** | Metal performance HUD (fps, frame time, GPU), VSync, one or several CPU cores for the game |

## Limitations

- **Tested on one Mac only:** an M1 MacBook Air (8 GB, fanless), macOS 26. Other Macs should work,
  but nobody has tried them yet.
- **30 fps.** The 60 fps mode is experimental: on the M1 it runs slower and hotter than 30.
- **Long first build** (45 to 90 minutes), and the first time a new effect appears it can stutter
  for a moment while its shader compiles. Shaders are cached, so later visits are smooth.
- **Heat:** the fanless Air gets hot in long sessions and macOS slows it down. Use
  **Cool & quiet** or a lower render resolution if the frame rate drops.
- **Dolby Digital 5.1 is experimental:** it takes over the HDMI output, can stutter, and works
  only with a TV or soundbar that accepts Dolby Digital. Use **Stereo** if anything sounds wrong.
- **Offline only:** online play, Autolog and other network features don't work.
- **No GamePad screen:** the Wii U GamePad's second screen (map, co-driver features) is not shown.
- **One game version:** only the USA base game is tested. Europe, Japan and updates are not.
- **Apple silicon only.** Intel Macs are not supported. The code also builds on Windows, but that
  is not packaged or supported here.
- **Not notarized:** the apps are built and signed on your own Mac, so macOS may ask once before
  opening Install.command.

## Help wanted: more powerful Macs

This port was built with only an M1 MacBook Air to test on, so it could only go as far as that Mac
allows. If you have a more powerful Mac (Pro or Max chips, more memory, a fan), please **fork it and
optimize it**: a true 60 fps mode, higher resolutions, fewer stutters, other game versions, and
anything else. Pull requests are welcome.

## Build it by hand

For development, or if you prefer the Terminal:

```sh
mac/setup_wiiu.sh /path/to/your/game.wua     # or the extracted folder; about 45-90 min on an M1
mac/launcher/build.sh                        # makes ~/Applications/NFS Most Wanted.app
mac/run_wiiu.sh                              # or play straight from the Terminal
```

`setup_wiiu.sh` skips steps already done, so running it again is quick. Everything made from your
game (`game_wiiu/`, `tools/wiiu/tekken/`) is git-ignored: never commit it. `mac/cleanup_build.sh --all`
removes the build files and tools afterwards (then play from the app, which carries its own libraries).

## How it works

- `mac/setup_wiiu.sh` clones the open-source
  [Golden-Fist-Launcher](https://github.com/Petexy/Golden-Fist-Launcher) Wii U static recompiler
  and runtime at a pinned commit (`tools/wiiu/tekken_base_commit.txt`) and applies this port's
  changes, `tools/wiiu/tekken_nfs_probe.patch`. It reads `code/Hawaii.rpx` from your copy,
  translates its PowerPC code to C++ on your Mac (about 370 MB) and compiles the game.
- The patch adds what Need for Speed needs: Cafe OS services, the GX2 graphics paths it uses, H.264
  movies ([h264bsd](https://github.com/oneam/h264bsd)), audio, MetalFX upscaling, widescreen, input
  and controller mapping, and Mac-specific speed and heat work.
- `mac/launcher/` is the SwiftUI launcher, `mac/run_wiiu.sh` starts the game with its settings,
  and `tools/installer/` is the Zen Installer app that runs all of it for you.

## Keeping it clean: rules for forks and downstream releases

This project only works because it **never distributes Electronic Arts' or Nintendo's work**. The
repository holds our runtime changes, launcher, installer and scripts, and nothing from the game.
Every player builds their own copy from their own game. If you fork this repository, mirror it,
or share builds with friends, the same rules apply to you.

**Never distribute any of these:**

| What | Why |
|---|---|
| The game: `.wua`, `.wud`, `.wux`, NUS files, extracted folders, `Hawaii.rpx`, title keys, `keys.txt` | the game itself, and Nintendo's keys |
| Extracted assets: models, textures, audio, video, text | the game's data |
| **The generated C++** (`game_wiiu/gen/`) | a mechanical translation of the game's code is still the game's code |
| **The compiled game** (`ttt2`, `NFS Most Wanted.app` after a build) | compiled game code |
| Shader and pipeline caches, saves, memory dumps, GPU captures, and logs with game memory | game data |

If you find game content in this repository or in a fork, please open an issue (without attaching
the content) so it can be removed.

## Credits

- [Golden-Fist-Launcher](https://github.com/Petexy/Golden-Fist-Launcher) by Petexy / Linexy (MIT):
  the Wii U static recompiler and runtime this port is built on.
- [h264bsd](https://github.com/oneam/h264bsd) (Apache 2.0): H.264 decoding for the game's movies.
- [Aften](https://aften.sourceforge.net) (LGPL 2.1): the Dolby Digital encoder, vendored in
  `tools/wiiu/aften` with its licence and changes noted.
- [MoltenVK](https://github.com/KhronosGroup/MoltenVK) and the LunarG Vulkan SDK, and
  [SDL](https://github.com/libsdl-org/SDL).
- [Cemu](https://github.com/cemu-project/Cemu) and [Dumpling](https://github.com/emiyl/dumpling),
  for getting your own game onto your Mac.
- The static-recompilation ports that showed the way, among them
  [BOTWRecomp](https://github.com/vasist15-source/BOTWRecomp) and
  [Liberty Pro Max](https://github.com/Awis13/liberty-pro-max).

## License and legal

This project's own code is under the MIT License (`LICENSE`). Third-party code keeps its own
licence: see `LICENSES/` and `tools/wiiu/aften/COPYING`.

No Electronic Arts or Nintendo code, data or keys are in this repository.

Need for Speed and Need for Speed: Most Wanted are trademarks of Electronic Arts Inc. Wii U is a
trademark of Nintendo. This project is not affiliated with or endorsed by Electronic Arts,
Criterion Games, Nintendo or Apple.

**Rights holders:** to have anything here taken down, open an issue. It will be taken down on
request, without dispute.

<sub>Made with the help of Claude Code.</sub>
