<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/zen-logo-white.png">
    <img src="docs/images/zen-logo.png" alt="Zen Recomp" width="120">
  </picture>
</p>

# Need.for.Speed.Most.Wanted.U-Zen

**Zen Recomp: Need for Speed: Most Wanted (2012), the Wii U edition *Most Wanted U*, running natively on
Apple silicon Macs.**

The game's own PowerPC code is statically recompiled to C++ and built for your Mac as an Apple silicon
program: no emulator, no Rosetta, no Wine, no virtual machine. That is the native part. Cafe OS (the
Wii U's system) is reimplemented in the port. Graphics go through a built-in Metal renderer: like every
recompilation, it translates the Wii U GPU's commands and shaders to Metal as the game runs, directly,
without Vulkan or MoltenVK in between. The game runs at a native 60 fps (every frame real, no frame
generation), and a launcher holds all of the port's options.

> **This repository contains no part of the game.** You build it on your own Mac from your own
> copy of Need for Speed: Most Wanted U (2012). Nothing it builds is meant to be shared.

**Beta.** It boots, races, saves and plays the open world at a native 60 fps. It was made and
tested on one Mac only, an M1 MacBook Air with 8 GB (see [Limitations](#limitations)). Expect rough
edges, and please report what you find in the issues.

<table>
  <tr>
    <td width="33%"><img src="docs/images/installer.png" alt="Zen Installer: checks the Mac, takes your .wua and builds the game"></td>
    <td width="33%"><img src="docs/images/launcher-graphics.png" alt="The launcher: graphics, display and performance settings"></td>
    <td width="33%"><img src="docs/images/launcher-controls.png" alt="The launcher: controller and keyboard settings"></td>
  </tr>
  <tr>
    <td><sub>The Zen Installer builds the game from your own copy.</sub></td>
    <td><sub>The launcher: graphics, MetalFX, picture shape, frame rate.</sub></td>
    <td><sub>Controllers and keyboard, both remappable.</sub></td>
  </tr>
</table>

- [What's new](#whats-new)
- [Updating from the first beta](#updating-from-the-first-beta)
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

## What's new

**December 2026: native 60**

- **Native 60 fps.** The game itself runs at 60: every frame is a real game frame, with no generated
  in-between frames and no flicker. On a fanless M1 MacBook Air, native 1080p (1920x1200) held 60 for a
  26-minute drive with the Mac hot.
- **The launcher picks for your Mac** on first start: Native 1080p 60 on base chips, 1440p on Pro chips,
  4K on Max and Ultra chips, and the picture shape that fills your screen (16:10 on MacBooks).
- **Faster game code:** lean float math, direct calls and a speed profile from real driving. Updating
  an existing install translates and builds the game again once.
- **Crash reports:** after a crash the launcher can open a GitHub issue with your Mac model, macOS,
  game settings and the end of the game log (name, folders and network details removed). You see the
  exact file first and submit it yourself.
- Smooth 60, 30 fps and 60 + frame generation 120 are still under **Advanced graphics**, as experimental.
- Fixed: slow motion or 30/60 jumps after switching away from the game.

**Earlier in December 2026: built-in Metal renderer**

- **Built-in Metal renderer.** The game no longer goes through Vulkan/MoltenVK: it has its own Metal
  renderer, so frames come out steadier and cost the GPU much less. It is used at 30 and 60 fps.
- **60 fps on macOS 26 or later.** The game runs at its own 30 fps and MetalFX frame generation adds a
  frame between each pair. Tested by driving on an M1 MacBook Air at 1920x1200 (16:10): steady 60.
  On older macOS, 60 fps mode plays at 30.
- **Lighter on the GPU.** The Wii U GamePad's second screen, which nobody sees, is no longer drawn,
  and car reflections update every other frame. That saves about 2 ms a frame and some heat.
- FXAA, sharpening, zoom-fill and VSync all work with the new renderer.
- **No more Vulkan SDK download:** the build used to fetch LunarG's 2.6 GB Vulkan SDK. It now
  installs the few parts it needs (about 50 MB) with Homebrew. Faster installs, much less disk.
- **The engine code is now a normal repository:** the port's changes to the Wii U runtime moved
  from one 16,000-line patch file into
  [Zen-recomp/nfs-mw-u-runtime](https://github.com/Zen-recomp/nfs-mw-u-runtime), a fork of
  Golden-Fist-Launcher with one commit per area (the Metal renderer, Cafe OS, GX2, audio, input,
  camera hooks). Updating an existing install rebuilds the game once (about 15 to 30 minutes on an M1).
- **True 60 and True 120 (experimental):** **Frame rate → True 60 fps** runs the game itself at 60
  instead of 30: its 1/30 s step becomes 1/60 (as in the PC version of the game) and it shows a frame
  every display refresh. On an M1 MacBook Air at 1280x720 (render scale 1x): 58-60 real frames/s while
  driving, with game speed and car physics unchanged (the same acceleration, second by second, as at
  30). Use render scale 1x on M1/M2 Airs. On a longer drive the Air's CPU cannot keep simulating 60
  game frames a second: after about 2 minutes it settles at about 45 frames/s, at full game speed.
  Pro/Max chips should hold 60.
  **True 120 fps** adds MetalFX frame generation on top (macOS 26 or later): 120 frames shown, for
  120 Hz screens on Pro/Max chips. On an M1 Air it overloads the GPU (about 42 real frames/s), and a
  60 Hz screen cannot show 120. Not yet play-tested: please report anything that looks too fast or slow
  (drifts, traffic, cops, cutscenes, menus).
- **Ultrawide (experimental):** **Picture shape → 21:9 ultrawide** or **32:9 super ultrawide**. The
  game shows more at the sides (Hor+) and the HUD keeps its shape. Untested on a real ultrawide
  monitor: if something looks wrong (pop-in at the edges, menus or effects not covering the screen),
  please open an issue with a screenshot.
- **Fixes from your reports:**
  - The launcher builds with Apple's Command Line Tools alone (no Xcode needed).
  - A `.wua` that also holds update v32 no longer stops on a checksum error: the port uses the base
    game.
  - The rare multi-core crash ("PM4 packet ... runs past the end") is not solved yet. If you hit it,
    choose **Advanced → Game CPU threads → One core (most stable)** in the launcher.

## Updating from the first beta

Running the install line again updates in place and keeps your save. If anything misbehaves after
that, do a clean install:

1. In the launcher, open **Saves** and click **Back up now**. The backup goes to
   `~/Documents/NFS Most Wanted Saves`. Do this first: the save lives inside the project folder.
2. Delete the `~/Need.for.Speed.Most.Wanted.U-Zen` folder and the **NFS Most Wanted** app.
3. Run the install line from [Quick start](#quick-start) again.
4. In the new launcher, open **Saves**, click **Restore a backup…** and pick the backup.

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

Keep the downloaded folder where it is: the app runs the game from it. To update, run the same line
again.

If the build stops, the installer shows why; the whole log is in `~/Library/Logs/Zen Installer.log`.
Please attach it when you open an issue.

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
pinned release (about a minute). No Vulkan SDK download any more.

## What stays on your Mac

**Needed to play** (keep these):

| What | Where |
|---|---|
| The app | `~/Applications/NFS Most Wanted.app` (or where you put it). It carries the libraries the game needs: shaderc and SDL3, plus the Vulkan loader and MoltenVK for the old renderer (`TTT2_GPU=vulkan`, unsupported fallback) |
| This folder | where you downloaded it: your saves (`game_wiiu/save`), settings and the game program (`tools/wiiu/tekken/build-mac/ttt2`) |
| Your game file | the `.wua` or folder you chose: the game reads it every time it starts |

**Only needed to build.** The installer removes these by itself when the build is done, about 750 MB
(only what it installed: tools you had before are left alone):

| What | Size |
|---|---|
| Build files: the translated C++ and the compiler's files | about 600 MB |
| Homebrew's cmake, ninja, pkgconf, zstd, sdl3 and the graphics libraries | about 150 MB |
| The LunarG Vulkan SDK in `~/VulkanSDK`, on Macs set up before December 9, 2026 | about 2.6 GB |

To do the same by hand: `mac/cleanup_build.sh --all` (or without `--all` for the build files only).
Apple's Command Line Tools and Homebrew itself stay: other apps often use them.
To build again later (a new version, or after cleaning), run the installer again: it puts back
whatever is missing.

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

## What you get

| | |
|---|---|
| **App** | NFS Most Wanted.app in Applications, with a one-page launcher: settings, controls, saves, **Play**. Runs in macOS Game Mode |
| **Frame rate** | the game's own 30 fps, or **60 fps** on macOS 26 or later: MetalFX frame generation, one generated frame between each two of the game's. Steady 60 on an M1 MacBook Air at 1280x720 and 1920x1200. Experimental: **True 60** (the game itself at 60) and **True 120** (true 60 + frame generation) |
| **Picture** | render at 360p to 1080p, upscaled by MetalFX to your screen; 16:9 with thin bars, true 16:10 widescreen, 21:9 and 32:9 ultrawide (experimental), zoom or stretch; output resolution; FXAA and sharpening |
| **Heat** | presets from **Cool & quiet** to **Quality**; the default keeps the fanless MacBook Air steady |
| **Controls** | Xbox, PlayStation (DualShock 4, DualSense) and other controllers macOS supports, with Xbox/PlayStation or Wii U button layout and analog throttle and brake; keyboard; both remappable |
| **Sound** | stereo (default) or 5.1 PCM; **Dolby Digital 5.1 (experimental)** for a TV or soundbar over HDMI |
| **Saves** | the launcher's **Saves** menu: back up, restore a backup, show backups, start a **new game** (the game itself has no way to wipe its progress). Backups go to `~/Documents/NFS Most Wanted Saves` |
| **Extras** | Metal performance HUD (fps, frame time, GPU), VSync, one or several CPU cores for the game |

## Limitations

- **Tested on one Mac only:** an M1 MacBook Air (8 GB, fanless), macOS 26. Other Macs should work,
  but nobody has tried them yet.
- **60 fps is frame generation.** The game itself still runs at 30 (as on the Wii U), so controls
  respond as at 30, and generated frames can smear a little at the screen edges in fast turns.
  It needs macOS 26 or later (on older macOS the game plays at 30) and was tested in fullscreen.
- **New renderer:** the built-in Metal renderer replaced Vulkan/MoltenVK for 30 and 60 fps (all
  launcher settings carried over: FXAA, sharpening, zoom-fill, VSync, car-reflection throttle).
  If something draws wrong that looked right before, please open an issue.
- **A rare crash:** "PM4 packet ... runs past the end of its command buffer" (about 2% of test
  runs, more on some Macs). In the launcher, Advanced -> Game CPU threads -> **One core (most stable)**
  avoids it, at the cost of some slow-motion in heavy scenes. A fix is being worked on.
- **Long first build** (about 15 to 90 minutes: 15 on an M1 Air in our last test, longer on a slow
  connection or a hot Mac), and the first time a new effect appears it can stutter
  for a moment while its shader compiles. Shaders are cached, so later visits are smooth.
- **Heat:** the fanless Air gets hot in long sessions and macOS slows it down. Use
  **Cool & quiet** or a lower render resolution if the frame rate drops.
- **Dolby Digital 5.1 is experimental:** it takes over the HDMI output, can stutter, and works
  only with a TV or soundbar that accepts Dolby Digital. Use **Stereo** if anything sounds wrong.
- **Offline only:** online play, Autolog and other network features don't work.
- **No GamePad screen:** the Wii U GamePad's second screen (map, co-driver features) is not shown.
- **One game version:** only the USA base game is tested. Europe and Japan are not. A `.wua` that
  also holds the game's update should work: the update is left out (the port is made from the base game).
- **Apple silicon only.** Intel Macs are not supported. The code also builds on Windows, but that
  is not packaged or supported here.
- **Not notarized:** the apps are built and signed on your own Mac, so macOS may ask once before
  opening Install.command.

## Help wanted: more powerful Macs

This port was built with only an M1 MacBook Air to test on, so it could only go as far as that Mac
allows. If you have a more powerful Mac (Pro or Max chips, more memory, a fan), please **fork it and
optimize it**: True 60 and True 120 on faster Macs and 120 Hz screens, higher resolutions, fewer stutters, other game versions, and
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

- `mac/setup_wiiu.sh` clones
  [nfs-mw-u-runtime](https://github.com/Zen-recomp/nfs-mw-u-runtime), this port's fork of the
  open-source [Golden-Fist-Launcher](https://github.com/Petexy/Golden-Fist-Launcher) Wii U static
  recompiler and runtime, at a pinned commit (`tools/wiiu/runtime_commit.txt`). **All the port's
  engine code lives there, one commit per area** (Cafe OS, GX2, the Metal renderer, audio, input,
  camera hooks), so it can be read and reviewed on GitHub. It reads `code/Hawaii.rpx` from your copy,
  translates its PowerPC code to C++ on your Mac (about 370 MB) and compiles the game.
- The fork adds what Need for Speed needs: Cafe OS services, the GX2 graphics paths it uses, a built-in
  Metal renderer (it translates the Wii U's GPU commands to Metal at run time, and its shaders from Latte
  to Metal through SPIR-V with SPIRV-Cross; a translation layer like DXMT or KosmicKrisp, but made for
  this one game and with no other graphics API in between), H.264 movies ([h264bsd](https://github.com/oneam/h264bsd)), audio, MetalFX upscaling
  and frame generation, widescreen, input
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
- [MoltenVK](https://github.com/KhronosGroup/MoltenVK), the Vulkan headers and loader, shaderc,
  [SPIRV-Cross](https://github.com/KhronosGroup/SPIRV-Cross) (Apache 2.0, shaders for the Metal
  renderer) and [SDL](https://github.com/libsdl-org/SDL).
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

<sub>Made with the help of Claude Code, Codex (GPT) and Gemini Neon (in Antigravity).</sub>
