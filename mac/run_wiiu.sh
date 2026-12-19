#!/bin/bash
# Runs the NFS Most Wanted U native port built by mac/setup_wiiu.sh.
#   mac/run_wiiu.sh [/path/to/nfsmwu.wua | extracted folder]     (default: the game given to setup_wiiu.sh)
# Useful env: TTT2_AUDIO_VOLUME=0 (mute), TTT2_INPUT_SCRIPT="30:plus,31:plus" (scripted pad),
#             NFS_TRACE_H264=1, TTT2_TRACE_FS=1, NFS_DUMP_THREADS="60" (see docs/WIIU_STATUS.md)
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GW="$ROOT/game_wiiu"
# Choices from the settings window (mac/settings.sh) override the defaults below; the environment wins over both.
if [ -f "$GW/settings.env" ]; then
  while IFS='=' read -r k v || [ -n "$k" ]; do
    v="${v%$'\r'}"
    if [[ "$k" =~ ^(NFS|TTT2)_[A-Za-z0-9_]+$ ]]; then
      [ -z "${!k+x}" ] && export "$k=$v"
    fi
  done < "$GW/settings.env"
fi
# Smooth 60 (the launcher's "Smooth 60"): the game runs at its own 30 and the renderer draws one in-between frame
# per tick (selective replay: camera, cars, wheels, shadows, props, lights, particles blended halfway), 60 on screen.
# Tested on an M1 Air (TEST 11, 2026-12-17). Each switch below can still be overridden from the environment.
if [ "${NFS_SMOOTH60:-0}" = 1 ]; then
  export TTT2_FPS=30
  for kv in NFS_METALFX=1 NFS_REPLAY60_ASYNC_SPATIAL=1 NFS_REPLAY60_DIRECT_REAL=1 NFS_METAL_PRESENT_THREAD=1 \
    NFS_REPLAY60=2 NFS_REPLAY60_POSONLY=4 NFS_REPLAY60_OBJ=1 NFS_REPLAY60_TASK22=1 NFS_REPLAY60_WHEELS=1 \
    NFS_REPLAY60_RESOLVE=1 NFS_REPLAY60_GLASS=1 NFS_REPLAY60_FAST=1 NFS_REPLAY60_THREAD=0 NFS_REPLAY60_BUDGET=0 \
    NFS_REPLAY60_ASYNC=1 NFS_REPLAY60_VEHICLES=1 NFS_REPLAY60_PLAYER_SHADOW=1 NFS_REPLAY60_REUSE_SHADOWS=2 \
    NFS_REPLAY60_REUSE_REFLECTIONS=1 NFS_REPLAY60_RECYCLE=1 NFS_REPLAY60_CAR_LABEL=1 NFS_REPLAY60_GLOW_CAM=1 \
    NFS_REPLAY60_HEAD_THROW=1 NFS_REPLAY60_PROPS=1 NFS_REPLAY60_TRAFFIC_GLOW=1 NFS_REPLAY60_PARTICLES=1 \
    NFS_REPLAY60_T9_PROPS=1 NFS_REPLAY60_T9_SHADOWS=1 NFS_REPLAY60_T9_LAMPS=1 NFS_REPLAY60_T9_SKIDS=1 \
    NFS_REPLAY60_T9_DUST=1 NFS_REPLAY60_T9_WHEELS=1 NFS_REPLAY60_T10_PROPS=1 NFS_REPLAY60_T10_SHADOWS=1 \
    NFS_REPLAY60_T10_SKIDS=1 NFS_REPLAY60_T10_LIGHTS=1 NFS_REPLAY60_T10_FLARE=1 NFS_REPLAY60_T10_CABLES=1 \
    NFS_REPLAY60_T10_TRUCKS=1 NFS_REPLAY60_T10_JUMP=1 NFS_GPU_SNAPSHOT=1 NFS_GPU_G_FILTERS=1 NFS_GPU_G_MIPS=1 \
    NFS_LOCK_BACKOFF=1 NFS_PM4_BULK=1 NFS_DEPTH_VIEWS=1 NFS_THREAD_QOS=1 NFS_DRAW_CACHE=1; do
    k="${kv%%=*}"; [ -z "${!k+x}" ] && export "$kv"
  done
  # High: output capped at 1200 lines (the launcher's 1200p output) keeps 1080p-class 60 within the M1's GPU.
  echo "Smooth 60: the game at 30 + one in-between frame per tick"
fi
GAME="${1:-}"
case "$GAME" in -psn_*) GAME="" ;; esac
[ -n "$GAME" ] || GAME="$(cat "$GW/game_path.txt" 2>/dev/null || true)"
[ -n "$GAME" ] || GAME="$GW/extracted/0005000010128800_v0"
[ -e "$GAME" ] || { echo "game not found: $GAME" >&2; exit 1; }
for b in /opt/homebrew/bin/brew /usr/local/bin/brew; do [ -x "$b" ] && eval "$("$b" shellenv)" && break; done
# The app (mac/launcher/build.sh) carries its own Vulkan loader, MoltenVK, shaderc and SDL3 in Contents/Frameworks:
# use those, so the game runs even after the Vulkan SDK and Homebrew's sdl3 are removed.
APP_FW=""
case "${NFS_TTT2_BIN:-}" in
  *.app/Contents/MacOS/*) APP_FW="$(dirname "$NFS_TTT2_BIN")/../Frameworks" ;;
esac
if [ -n "$APP_FW" ] && [ -f "$APP_FW/../Resources/MoltenVK_icd.json" ] && [ -f "$APP_FW/libvulkan.1.dylib" ]; then
  APP_FW="$(cd "$APP_FW" && pwd)"
  export VK_DRIVER_FILES="${VK_DRIVER_FILES:-$(cd "$APP_FW/../Resources" && pwd)/MoltenVK_icd.json}"
  export DYLD_LIBRARY_PATH="$APP_FW${DYLD_LIBRARY_PATH:+:$DYLD_LIBRARY_PATH}"
  VULKAN_SDK="${VULKAN_SDK:-none}"  # skip the SDK below
fi
if [ -z "${VULKAN_SDK:-}" ]; then
  VK_SETUP="$(ls -d "$HOME"/VulkanSDK/*/setup-env.sh 2>/dev/null | sort -V | tail -1 || true)"
  # shellcheck disable=SC1090
  [ -n "$VK_SETUP" ] && { set +u; source "$VK_SETUP"; set -u; }
fi
# The loader must find MoltenVK's driver manifest.
if [ -z "${VK_ICD_FILENAMES:-}${VK_DRIVER_FILES:-}" ] && [ -n "${VULKAN_SDK:-}" ] && [ -f "$VULKAN_SDK/share/vulkan/icd.d/MoltenVK_icd.json" ]; then
  export VK_DRIVER_FILES="$VULKAN_SDK/share/vulkan/icd.d/MoltenVK_icd.json"
fi
if [ -n "${VULKAN_SDK:-}" ] && [ "$VULKAN_SDK" != none ]; then
  export DYLD_LIBRARY_PATH="$VULKAN_SDK/lib${DYLD_LIBRARY_PATH:+:$DYLD_LIBRARY_PATH}"
fi
mkdir -p "$GW/save"
export CAFE_RPX=Hawaii.rpx
export TTT2_SAVE_DIR="${TTT2_SAVE_DIR:-$GW/save}"
# M1 with 8 GB: native 1280x720 render scale by default (the PC default is 3x); TTT2_SCALE=2 to try more.
export TTT2_SCALE="${TTT2_SCALE:-1}"
# Mac defaults (each can be overridden): fullscreen, 16:9 picture with bars on the 16:10 screen (NFS_FILL=2 zoom-fill, 1 stretch),
# three guest locks (one per Cafe core, see below), TBDR barrier/clear savings.
export TTT2_FULLSCREEN="${TTT2_FULLSCREEN:-1}"
export NFS_FILL="${NFS_FILL:-0}"  # 0 = 16:9 with bars, 1 = stretch, 2 = zoom-fill
# The game's own 30 fps (60 fps: see below).
export TTT2_FPS="${TTT2_FPS:-30}"
# The native Metal renderer (no MoltenVK) draws the game at 30 and 60 fps. 60 fps (the launcher's "60 fps",
# TTT2_FPS=120) adds MetalFX frame interpolation on macOS 26 or later: one generated frame between the game's own
# 30 (2026-12-09, M1 Air: 1280x720 and 1920x1200 16:10 both measured 30 real + 30 generated frames/s, 95-100% of
# frames 16.7 ms apart, HUD kept sharp). Generation runs at about 1280 pixels wide whatever the render scale (full
# size at 1920x1200 = 33 ms GPU on the M1). Older macOS has no frame interpolation: 60 fps falls back to 30.
# NFS_INTERP_SCALE=0.5..1 sets the generation size. (TTT2_GPU=vulkan: the old MoltenVK renderer, unsupported.)
export TTT2_GPU="${TTT2_GPU:-metal}"
MACOS_MAJOR="$(sw_vers -productVersion 2>/dev/null | cut -d. -f1)"
# Experimental: the game itself at 60 (NFS_TRUE60: its 1/30 s step becomes 1/60, a frame every display refresh).
# 2026-12-09, M1 Air at 1280x720: 58-60 real frames/s while driving, game speed and car physics unchanged.
#   true60  = 60 real frames.
#   true120 = 60 real + MetalFX frame generation = 120 shown: for 120 Hz screens and Pro/Max chips (on the M1 Air it
#             overloads the GPU: about 42 real frames/s). macOS 26 or later, else true 60.
case "$TTT2_FPS" in
  true60|true120)
    if [ "$TTT2_GPU" = metal ]; then
      MODE="$TTT2_FPS"
      export NFS_TRUE60=1 TTT2_FPS=60
      if [ "$MODE" = true120 ]; then
        if [ "${MACOS_MAJOR:-0}" -ge 26 ] 2>/dev/null; then
          export NFS_METALFX_INTERP=1 NFS_METAL_PRESENT_THREAD=1 NFS_METALFX_PRESET=off
          case "$TTT2_SCALE" in 1) NFS_INTERP_DEFAULT=1 ;; 1.5) NFS_INTERP_DEFAULT=0.67 ;; *) NFS_INTERP_DEFAULT=0.5 ;; esac
          export NFS_INTERP_SCALE="${NFS_INTERP_SCALE:-$NFS_INTERP_DEFAULT}"
          echo "True 120 (experimental): the game at 60 + MetalFX frame interpolation"
        else
          echo "True 120 needs macOS 26 or later (MetalFX frame interpolation): playing at true 60"
        fi
      else
        # Native 60 (2026-12-20, M1 Air, native 1080p, 26 min hot drive: 59.9 shown, 0 dropped). Every switch can be
        # overridden from settings.env or the environment.
        for kv in NFS_COALESCE_SUBMIT=1 NFS_METAL_PRESENT_THREAD=1 NFS_N60_TIMES=1 NFS_N60_PRESENT=1 NFS_N60_FAST_DRAW=1 \
                  NFS_N60_GLOCK_DIRECT=1 NFS_N60_PACE=1 NFS_N60J_WAKE=1 NFS_LOCK_BACKOFF=1 NFS_PM4_BULK=1 NFS_DEPTH_VIEWS=1 \
                  NFS_THREAD_QOS=1 NFS_DRAW_CACHE=1 NFS_SMOOTH60=0 NFS_BT_THERMAL=0 NFS_N60L_FAST_RESV=1 NFS_N60L_CLOCK_SLEEP=1 \
                  NFS_HD60_TILES=1 NFS_HD60_COPIES=1 NFS_SKIP_DRC_RENDER=1 NFS_GPU1080_PACE_FIX=1 NFS_GPU1080_HALF_REFL=1 \
                  NFS_GPU1080_HALF_FX=1 NFS_GPU1080_FAST_CUBE=1 NFS_PRES_DEDICATED_QUEUE=1 NFS_PRES_PACING=1; do
          k="${kv%%=*}"; [ -z "${!k+x}" ] && export "$kv"
        done
        # Direct panel present caps the drawable at 1920x1200: only for native 720p/1080p without MetalFX.
        case "${TTT2_SCALE:-1}" in 1|1.5) [ "${NFS_METALFX:-0}" = 1 ] || export NFS_N60_PANEL="${NFS_N60_PANEL:-1}" ;; esac
        echo "Native 60: the game itself at 60 (render scale ${TTT2_SCALE:-1})"
      fi
    else
      export TTT2_FPS=30
    fi
    ;;
esac
if [ "$TTT2_FPS" = 120 ] && [ "$TTT2_GPU" = metal ]; then
  export TTT2_FPS=30
  if [ "${MACOS_MAJOR:-0}" -ge 26 ] 2>/dev/null; then
    export NFS_METALFX_INTERP=1 NFS_METAL_PRESENT_THREAD=1 NFS_METALFX_PRESET=off
    case "$TTT2_SCALE" in 1) NFS_INTERP_DEFAULT=1 ;; 1.5) NFS_INTERP_DEFAULT=0.67 ;; *) NFS_INTERP_DEFAULT=0.5 ;; esac
    export NFS_INTERP_SCALE="${NFS_INTERP_SCALE:-$NFS_INTERP_DEFAULT}"
    echo "60 fps: MetalFX frame interpolation (render scale $TTT2_SCALE, generation x$NFS_INTERP_SCALE)"
  else
    echo "60 fps needs macOS 26 or later (MetalFX frame interpolation): playing at 30 fps"
  fi
fi
# 30 fps steadiness (2026-12-10, M1 Air, hot, tester 12 min incl. police chases: 66 of 72 ten-second windows at
# 29.9-30.0 fps, worst 28.8; before, dips to 24-27). NFS_GX2_DL_NOLOCK: the game's three draw-list threads no longer
# queue on one lock. NFS_ADAPTIVE_FLIP (game's own 30 only): a frame done just after its refresh shows at once
# instead of a whole refresh later (50 ms). Set either to 0 to undo.
export NFS_GX2_DL_NOLOCK="${NFS_GX2_DL_NOLOCK:-1}"
if [ "$TTT2_FPS" = 30 ] && [ -z "${NFS_METALFX_INTERP-}" ] && [ -z "${NFS_TRUE60-}" ]; then
  export NFS_ADAPTIVE_FLIP="${NFS_ADAPTIVE_FLIP:-1}"
fi
# Three cores in parallel (2026-12-07: the 0xCD crash was our zlib stream keying, fixed; Mac 2/2 x 240 s clean, main
# thread gets 47% of a core instead of 28% = less slow-motion in heavy scenes, ~+6 C). NFS_LOCK_SPLIT=one = old mode.
export NFS_LOCK_SPLIT="${NFS_LOCK_SPLIT:-g120}"
# ...but the game's streaming threads (file system, world loader) get their own lock, so the map loads while the
# main thread runs instead of queueing behind it (late map pieces / falling through the road). NFS_LOCK_APART= to undo.
export NFS_LOCK_APART="${NFS_LOCK_APART-}"  # opt-in: "CgsFileSystem,Load Thread" (car sank once with it; under test)
export NFS_TBDR_BARRIERS="${NFS_TBDR_BARRIERS:-1}"
export NFS_DEFER_CLEAR="${NFS_DEFER_CLEAR:-1}"
# Xbox/PlayStation layout — the bottom face button is A (confirm), right is B (back). NFS_SWAP_AB=0 = Wii U positions.
export NFS_SWAP_AB="${NFS_SWAP_AB:-1}"
# GPU heat (2026-12-07, M1 Air drive test: SoC 87.5 -> 73.9 C avg, GPU 17.9 -> 14.0 ms/frame, same picture):
# fewer render passes/barriers, batched submissions, no hidden GamePad screen, car reflections redrawn every 3rd
# frame, 4x instead of 16x texture filtering. Set any of them to 0 to undo.
export NFS_TBDR_OPT="${NFS_TBDR_OPT:-1}"
export NFS_COALESCE_SUBMIT="${NFS_COALESCE_SUBMIT:-1}"
export NFS_SKIP_DRC_RENDER="${NFS_SKIP_DRC_RENDER:-1}"
export NFS_CUBE_THROTTLE="${NFS_CUBE_THROTTLE:-3}"
export NFS_PASS_MERGE2="${NFS_PASS_MERGE2:-1}"
export NFS_ANISO="${NFS_ANISO:-2}"
# MetalFX spatial upscale 720p -> 1080p (fullscreen): +2 C / +0.7 ms GPU with the heat switches above (2026-12-07).
export NFS_METALFX="${NFS_METALFX:-1}"
# Metal performance HUD (launcher switch; settings.env only carries NFS_/TTT2_ keys): fps, frame time, GPU, resolution.
if [ "${NFS_METAL_HUD:-0}" = "1" ]; then export MTL_HUD_ENABLED=1; fi
# Shaders compile in the background (a new object can appear a few frames late instead of the game stopping
# for a moment while Metal compiles it), and the ones used before on this Mac are made ready before the game
# starts (NFS_PRECOMPILE=0 skips that step).
export TTT2_ASYNC_SHADERS="${TTT2_ASYNC_SHADERS:-1}"
# A new area brings dozens of new pipelines at once; with only 4 allowed to wait for the 2 workers the rest were built
# while the game waited (a 0.6 s freeze). Let them all queue (their objects show a few frames late), 3 workers.
export TTT2_QUEUED_PIPELINES="${TTT2_QUEUED_PIPELINES:-64}"
export TTT2_LATE_PIPELINES="${TTT2_LATE_PIPELINES:-64}"
export TTT2_SHADER_THREADS="${TTT2_SHADER_THREADS:-3}"
# Logs next to the save, like play.bat on Windows.
mkdir -p "$GW/logs"
# NFS_BUILD=build-mac-strict: the NFS_ARM_STRICT=1 build (acquire/release guest memory, multi-core test)
cd "$ROOT/tools/wiiu/tekken/${NFS_BUILD:-build-mac}"
# The Game Mode app (mac/make_app.sh) runs the copy of ttt2 inside its bundle so macOS sees a game.
BIN="${NFS_TTT2_BIN:-./ttt2}"
if [ "$TTT2_GPU" = metal ]; then
  # The native renderer warms the Metal shaders cached on this Mac itself, in the game (NFS_PRECOMPILE=0 skips);
  # the separate --precompile run below is for the old Vulkan renderer.
  export NFS_PRECOMPILE="${NFS_PRECOMPILE:-1}"
  exec "$BIN" "$GAME"
fi
# Metal HUD on: macOS keeps a separate compiled-shader cache for HUD processes (and per bundle vs standalone binary).
# The first HUD start recompiles every cached shader (~2 min on the M1 with a 47 MB cache) before the first frame =
# a long black screen; later starts are instant. Warm it here once per macOS build + binary kind,
# only when a pipeline list actually exists, without letting a precompile failure abort launch under set -e.
if [ "${MTL_HUD_ENABLED:-0}" = "1" ]; then
  CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/ttt2"
  BIN_KIND="cli"
  case "$BIN" in *.app/Contents/MacOS/*) BIN_KIND="app" ;; esac
  HUD_MARK="$CACHE_DIR/hud-warm-$(sw_vers -buildVersion 2>/dev/null)-$BIN_KIND"
  if [ -s "$CACHE_DIR/pipelines.list" ] && [ ! -f "$HUD_MARK" ]; then
    osascript -e 'display notification "First start with the Metal HUD: preparing shaders once (about 1-2 minutes)." with title "NFS Most Wanted"' >/dev/null 2>&1 || true
    echo "Metal HUD: preparing shaders once (about 1-2 minutes)..."
    if (unset TTT2_SHADER_THREADS; "$BIN" --precompile); then
      mkdir -p "$CACHE_DIR" && touch "$HUD_MARK"
    else
      echo "(Metal HUD shader warm-up skipped)"
    fi
    NFS_PRECOMPILE=0
  fi
fi
if [ "${NFS_PRECOMPILE:-1}" != "0" ]; then
  echo "Preparing shaders used before on this Mac..."
  (unset TTT2_SHADER_THREADS; "$BIN" --precompile) || echo "(shader preparation skipped)"
fi
# The settings this run uses (for bug reports; paths are left out).
echo "settings: $(env | grep -E '^(NFS|TTT2|MTL_HUD)_' | grep -vE '_(DIR|BIN|PATH|ROOT|FILE)=' | sort | tr '\n' ' ')"
exec "$BIN" "$GAME"
