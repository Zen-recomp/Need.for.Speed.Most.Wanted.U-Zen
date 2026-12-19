#!/bin/bash
# One-shot setup + build of the NFS Most Wanted U (Wii U) native port on an Apple-silicon Mac.
#
#   mac/setup_wiiu.sh /path/to/nfsmwu.wua          (a Cemu .wua of YOUR disc; or an extracted folder with code/)
#
# What it does (each step is skipped when already done, so re-running is cheap):
#   1. checks the Mac (arm64, Xcode CLT, Homebrew) and installs cmake/ninja/sdl3/zstd/pkg-config if missing
#   2. installs the graphics libraries with Homebrew (Vulkan headers + loader, MoltenVK, shaderc, SPIRV-Cross;
#      a Mac already built with LunarG's Vulkan SDK in ~/VulkanSDK keeps using it)
#   3. clones this port's Wii U runtime (a fork of Golden-Fist-Launcher, MIT: github.com/Zen-recomp/nfs-mw-u-runtime)
#      at the commit in tools/wiiu/runtime_commit.txt; clones h264bsd (Apache 2.0) at the pinned commit
#   4. builds the recompiler, pulls code/Hawaii.rpx out of the .wua, translates it to C++ (stays on this Mac)
#   5. builds the game program: tools/wiiu/tekken/build-mac/ttt2
# Then play with mac/run_wiiu.sh. Game files and generated code never leave this machine (git-ignored).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
W="$ROOT/tools/wiiu"
GAME="${1:-${GAME:-}}"
say() { printf '\n== %s\n' "$*"; }
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

say "Checking the Mac"
[ "$(uname -s)" = Darwin ] || die "run this on macOS"
[ "$(uname -m)" = arm64 ] || die "this script targets Apple silicon (arm64)"
sw_vers
xcode-select -p >/dev/null 2>&1 || die "Xcode command line tools missing: run  xcode-select --install  then re-run"
clang --version | head -1
# non-interactive shells (ssh) do not load the Homebrew PATH
for b in /opt/homebrew/bin/brew /usr/local/bin/brew; do [ -x "$b" ] && eval "$("$b" shellenv)" && break; done
command -v brew >/dev/null || die "Homebrew missing: see https://brew.sh"
# Generated code is ~370 MB of C++ in 157 shards; each compile job needs 1-2 GB. 8 GB Macs: 3 jobs.
RAM_GB=$(( $(sysctl -n hw.memsize) / 1073741824 ))
JOBS="${JOBS:-$(( RAM_GB / 3 > 1 ? RAM_GB / 3 : 1 ))}"
echo "RAM ${RAM_GB} GB -> ${JOBS} parallel compile jobs (override with JOBS=n)"
# What this script installs is listed in game_wiiu/installed_by_setup.txt: mac/cleanup_build.sh removes exactly
# that after the app is made (never tools that were on the Mac before).
mkdir -p "$ROOT/game_wiiu"; INSTALLED="$ROOT/game_wiiu/installed_by_setup.txt"; touch "$INSTALLED"
installed() { grep -qxF "$1" "$INSTALLED" || echo "$1" >> "$INSTALLED"; }
for f in cmake ninja sdl3 zstd pkgconf; do
  brew list --formula "$f" >/dev/null 2>&1 || { brew install "$f" && installed "brew:$f"; }
done
command -v python3 >/dev/null || { brew install python && installed "brew:python"; }
cmake --version | head -1; ninja --version

say "Graphics libraries (Vulkan headers and loader, MoltenVK, shaderc, SPIRV-Cross)"
# Homebrew's packages (about 50 MB) and SPIRV-Cross built from source. A Mac set up before 2026-12-09 has LunarG's Vulkan SDK (about 2.6 GB) in
# ~/VulkanSDK: its build keeps using it (switching would rebuild everything); mac/cleanup_build.sh --all removes it.
if [ -z "${VULKAN_SDK:-}" ] && [ "${NFS_BREW_VULKAN:-0}" != 1 ]; then
  VK_SETUP="$(ls -d "$HOME"/VulkanSDK/*/setup-env.sh 2>/dev/null | sort -V | tail -1 || true)"
  # shellcheck disable=SC1090
  [ -n "$VK_SETUP" ] && [ -f "$W/tekken/build-mac/CMakeCache.txt" ] && { set +u; source "$VK_SETUP"; set -u; }
fi
if [ -n "${VULKAN_SDK:-}" ] && [ "${NFS_BREW_VULKAN:-0}" != 1 ]; then
  echo "Vulkan SDK: $VULKAN_SDK"
  MOLTENVK_LIB="$VULKAN_SDK/lib/libMoltenVK.dylib"
  SHADERC_LIB="$VULKAN_SDK/lib/libshaderc_shared.dylib"; SHADERC_INC="$VULKAN_SDK/include"
else
  unset VULKAN_SDK
  # A build configured with a Vulkan SDK that is gone (removed after an earlier build): configure afresh.
  if grep -q "VulkanSDK" "$W/tekken/build-mac/CMakeCache.txt" 2>/dev/null; then rm -f "$W/tekken/build-mac/CMakeCache.txt"; fi
  for f in vulkan-headers vulkan-loader molten-vk shaderc; do
    brew list --formula "$f" >/dev/null 2>&1 || { brew install "$f" && installed "brew:$f"; }
  done
  MOLTENVK_LIB="$(brew --prefix molten-vk)/lib/libMoltenVK.dylib"
  SHADERC_LIB="$(brew --prefix shaderc)/lib/libshaderc_shared.dylib"; SHADERC_INC="$(brew --prefix shaderc)/include"
  [ -f "$(brew --prefix vulkan-loader)/lib/libvulkan.dylib" ] || die "no libvulkan.dylib from Homebrew's vulkan-loader"
  echo "Homebrew: vulkan-loader, molten-vk, shaderc"
  # SPIRV-Cross (Latte shaders -> Metal): built here at the Vulkan SDK's release. Homebrew's is older and its Metal
  # shaders cost the GPU twice the time (2026-12-09, M1 Air: 21 ms against 11.5 ms per frame, same scene).
  SPC_TAG="vulkan-sdk-1.4.363.0"; SPC="$W/spirv-cross"
  if [ "$(cat "$SPC/install/.tag" 2>/dev/null)" != "$SPC_TAG" ]; then
    rm -rf "$SPC"
    git clone -q --depth 1 --branch "$SPC_TAG" https://github.com/KhronosGroup/SPIRV-Cross.git "$SPC/src"
    cmake -S "$SPC/src" -B "$SPC/build" -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$SPC/install"       -DSPIRV_CROSS_SHARED=OFF -DSPIRV_CROSS_CLI=OFF -DSPIRV_CROSS_ENABLE_TESTS=OFF >/dev/null
    cmake --build "$SPC/build" --target install -j "$JOBS" >/dev/null
    echo "$SPC_TAG" > "$SPC/install/.tag"
    rm -rf "$SPC/src" "$SPC/build"
  fi
  [ -f "$SPC/install/lib/libspirv-cross-msl.a" ] || die "SPIRV-Cross build failed"
  SPIRV_CROSS_ARG=(-DNFS_SPIRV_CROSS_ROOT="$SPC/install")
  echo "SPIRV-Cross $SPC_TAG"
fi
[ -f "$MOLTENVK_LIB" ] || die "no libMoltenVK.dylib ($MOLTENVK_LIB)"
[ -f "$SHADERC_LIB" ] || die "shaderc not found"
echo "shaderc: $SHADERC_LIB"

say "Sources: Wii U runtime (pinned), h264bsd (pinned)"
RUNTIME_REPO="https://github.com/Zen-recomp/nfs-mw-u-runtime.git"
RUNTIME_COMMIT="$(tr -d '\r\n' < "$W/runtime_commit.txt")"
H264_COMMIT="$(tr -d '\r\n' < "$W/h264bsd_commit.txt")"
if [ ! -d "$W/tekken/.git" ]; then
  git clone "$RUNTIME_REPO" "$W/tekken"
  git -C "$W/tekken" checkout -q "$RUNTIME_COMMIT"
  echo "runtime $RUNTIME_COMMIT"
elif [ "$(git -C "$W/tekken" rev-parse HEAD 2>/dev/null)" != "$RUNTIME_COMMIT" ]; then
  # An update, or an install from before the fork (upstream + a patch file): move to the pinned commit. The build
  # folder and the third-party sources stay, so only the changed runtime files are rebuilt.
  echo "runtime: moving to $RUNTIME_COMMIT"
  git -C "$W/tekken" remote set-url origin "$RUNTIME_REPO"
  git -C "$W/tekken" fetch -q origin
  git -C "$W/tekken" checkout -q -f "$RUNTIME_COMMIT"
  git -C "$W/tekken" clean -fdq -e build-mac -e third_party
else
  echo "runtime $RUNTIME_COMMIT"
fi
[ -d "$W/tekken/third_party/ZArchive" ] || (cd "$W/tekken" && python3 tools/setup_deps.py)
if [ ! -d "$W/h264bsd/.git" ]; then
  git clone https://github.com/oneam/h264bsd.git "$W/h264bsd"
  git -C "$W/h264bsd" checkout -q "$H264_COMMIT"
fi

BUILD="$W/tekken/build-mac"
CMAKE_ARGS=(-G Ninja -DCMAKE_BUILD_TYPE=Release -DNFS_PROBE=ON
            -DVulkan_MoltenVK_LIBRARY="$MOLTENVK_LIB"
            -DSHADERC_LIBRARY="$SHADERC_LIB" -DCMAKE_CXX_FLAGS="-I$SHADERC_INC"
            -DCMAKE_PREFIX_PATH="$(brew --prefix)" ${SPIRV_CROSS_ARG[@]+"${SPIRV_CROSS_ARG[@]}"}
            -DNFS_DIRECT_CALLS=ON -DNFS_FP_LEAN=ON)
# Native 60 build (2026-12-20): direct calls + lean float math, and a speed profile (PGO) recorded on an M1 Air
# driving the game (function names and counts only). Together they are what lets native 1080p hold 60.
PGO_ZST="$W/pgo/nfs.profdata.zst"; PGO="$W/pgo/nfs.profdata"
if [ -f "$PGO_ZST" ]; then
  if [ ! -f "$PGO" ] || [ "$PGO_ZST" -nt "$PGO" ]; then zstd -d -q -f "$PGO_ZST" -o "$PGO"; fi
  CMAKE_ARGS+=(-DNFS_PGO="$PGO")
fi

say "Tools: recompiler + .wua extractor"
# After mac/cleanup_build.sh the cache still names the deleted game_wiiu/gen: configure the tools without it
# (else "include could not find .../gen/sources.cmake" on every update after an install).
TOOLS_ARGS=()
CACHED_GEN="$(sed -n 's/^TTT2_GENERATED_DIR:PATH=//p' "$BUILD/CMakeCache.txt" 2>/dev/null || true)"
if [ -n "$CACHED_GEN" ] && [ ! -f "$CACHED_GEN/sources.cmake" ]; then TOOLS_ARGS=(-DTTT2_GENERATED_DIR=); fi
cmake -S "$W/tekken" -B "$BUILD" "${CMAKE_ARGS[@]}" ${TOOLS_ARGS[@]+"${TOOLS_ARGS[@]}"}
cmake --build "$BUILD" --target cafe-recomp wua_extract -j "$JOBS"

say "Game code"
GW="$ROOT/game_wiiu"; mkdir -p "$GW"
RPX="$GW/extracted/0005000010128800_v0/code/Hawaii.rpx"
if [ ! -f "$RPX" ]; then
  [ -n "$GAME" ] || die "give the game: mac/setup_wiiu.sh /path/to/nfsmwu.wua (or an extracted folder)"
  if [ -d "$GAME" ]; then
    RPX="$(find "$GAME" -name Hawaii.rpx | head -1)"
  else
    "$BUILD/wua_extract" extract-analysis "$GAME" "$GW/extracted"
    # The base game's program (a .wua may also hold update v32, whose Hawaii.rpx the port is not made from).
    RPX="$GW/extracted/0005000010128800_v0/code/Hawaii.rpx"
    [ -f "$RPX" ] || RPX="$(find "$GW/extracted" -name Hawaii.rpx | head -1)"
  fi
fi
[ -f "$RPX" ] || die "code/Hawaii.rpx not found"
RPX_SHA="$(shasum -a 256 "$RPX" | cut -d' ' -f1)"
echo "Hawaii.rpx SHA-256: $RPX_SHA"
if [ "$RPX_SHA" != 074e1eef1bc4b3f064a249a2918daa6ea120c43e41aa7b0a3f52620c650dc785 ]; then
  echo "WARNING: this is not the tested game version (USA, WUP-P-ANSE, no update). The build goes on, but it may not work."
fi
GEN="$GW/gen"
# The game code is translated again when the translation options or the runtime change (the stamp says which).
GEN_STAMP="flags=--any-rpx --direct-calls --fp-lean ps_fastpath=1 runtime=$RUNTIME_COMMIT"
if [ ! -f "$GEN/sources.cmake" ] || [ "$(cat "$GEN/.recomp_stamp" 2>/dev/null)" != "$GEN_STAMP" ]; then
  rm -rf "$GEN"
  NFS_PS_FASTPATH=1 "$BUILD/recomp/cafe-recomp" "$RPX" "$GEN" --any-rpx --direct-calls --fp-lean
  printf '%s\n' "$GEN_STAMP" > "$GEN/.recomp_stamp"
fi

say "Game program (this is the long step: ~370 MB of generated C++)"
cmake -S "$W/tekken" -B "$BUILD" "${CMAKE_ARGS[@]}" -DTTT2_GENERATED_DIR="$GEN"
time cmake --build "$BUILD" --target ttt2 -j "$JOBS"
ls -la "$BUILD/ttt2"
# remember where the game is for run_wiiu.sh
if [ -n "$GAME" ]; then printf '%s\n' "$(cd "$(dirname "$GAME")" && pwd)/$(basename "$GAME")" > "$GW/game_path.txt"; fi
say "Done. Build the app: mac/launcher/build.sh   (or play from Terminal: mac/run_wiiu.sh)"
