#!/bin/bash
# One-shot setup + build of the NFS Most Wanted U (Wii U) native port on an Apple-silicon Mac.
#
#   mac/setup_wiiu.sh /path/to/nfsmwu.wua          (a Cemu .wua of YOUR disc; or an extracted folder with code/)
#
# What it does (each step is skipped when already done, so re-running is cheap):
#   1. checks the Mac (arm64, Xcode CLT, Homebrew) and installs cmake/ninja/sdl3/zstd/pkg-config if missing
#   2. finds the LunarG Vulkan SDK in ~/VulkanSDK (MoltenVK + Vulkan loader + shaderc); set VULKAN_SDK_ZIP=<file>
#      to install it from a zip copied from another machine (the Mac's own download was very slow last time)
#   3. clones the Tekken TT2 Wii U runtime (Golden-Fist-Launcher, MIT) at the pinned commit and applies
#      tools/wiiu/tekken_nfs_probe.patch; clones h264bsd (Apache 2.0) at the pinned commit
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

say "Vulkan SDK (MoltenVK, loader, shaderc)"
if [ -z "${VULKAN_SDK:-}" ]; then
  VK_SETUP="$(ls -d "$HOME"/VulkanSDK/*/setup-env.sh 2>/dev/null | sort -V | tail -1 || true)"
  if [ -z "$VK_SETUP" ]; then
    VKTMP="$(mktemp -d)"
    if [ -f "${VULKAN_SDK_ZIP:-}" ]; then cp "$VULKAN_SDK_ZIP" "$VKTMP/vulkan_sdk.zip"
    else curl -fL -o "$VKTMP/vulkan_sdk.zip" "https://sdk.lunarg.com/sdk/download/latest/mac/vulkan_sdk.zip"; fi
    (cd "$VKTMP" && unzip -q vulkan_sdk.zip)
    VKAPP="$(find "$VKTMP" -maxdepth 2 -name '*.app' | head -1)"
    VKVER="$(basename "$VKAPP" .app | sed 's/[^0-9.]//g')"
    "$VKAPP/Contents/MacOS/$(basename "$VKAPP" .app)" --root "$HOME/VulkanSDK/${VKVER:-latest}" \
      --accept-licenses --default-answer --confirm-command install copy_only=1 || die "Vulkan SDK install failed"
    installed "vulkansdk:$HOME/VulkanSDK/${VKVER:-latest}"
    VK_SETUP="$(ls -d "$HOME"/VulkanSDK/*/setup-env.sh 2>/dev/null | sort -V | tail -1 || true)"
  fi
  [ -n "$VK_SETUP" ] || die "Vulkan SDK not found"
  # shellcheck disable=SC1090
  set +u; source "$VK_SETUP"; set -u  # LunarG's script reads unset variables
fi
echo "VULKAN_SDK=$VULKAN_SDK"
[ -f "$VULKAN_SDK/lib/libvulkan.dylib" ] || die "no libvulkan.dylib in $VULKAN_SDK/lib"
[ -f "$VULKAN_SDK/lib/libMoltenVK.dylib" ] || die "no libMoltenVK.dylib in $VULKAN_SDK/lib"
# shaderc (GLSL -> SPIR-V at run time): the SDK's, else Homebrew's (its own include dir, so nothing else is shadowed)
SHADERC_LIB="$VULKAN_SDK/lib/libshaderc_shared.dylib"; SHADERC_INC="$VULKAN_SDK/include"
if [ ! -f "$SHADERC_LIB" ] || [ ! -f "$SHADERC_INC/shaderc/shaderc.h" ]; then
  brew list --formula shaderc >/dev/null 2>&1 || { brew install shaderc && installed "brew:shaderc"; }
  SHADERC_LIB="$(brew --prefix shaderc)/lib/libshaderc_shared.dylib"; SHADERC_INC="$(brew --prefix shaderc)/include"
fi
[ -f "$SHADERC_LIB" ] || die "shaderc not found"
echo "shaderc: $SHADERC_LIB"

say "Sources: Wii U runtime (pinned) + NFS patch, h264bsd (pinned)"
TEKKEN_COMMIT="$(tr -d '\r\n' < "$W/tekken_base_commit.txt")"
H264_COMMIT="$(tr -d '\r\n' < "$W/h264bsd_commit.txt")"
if [ ! -d "$W/tekken/.git" ]; then
  git clone https://github.com/Petexy/Golden-Fist-Launcher.git "$W/tekken"
  git -C "$W/tekken" checkout -q "$TEKKEN_COMMIT"
  git -C "$W/tekken" apply --ignore-whitespace "$W/tekken_nfs_probe.patch"
  echo "patched $TEKKEN_COMMIT"
  FRESH_TEKKEN=1
else
  echo "tools/wiiu/tekken exists"
fi
# A newer patch (after a quick-install update): back to the pinned commit and apply it again. The build folder and
# the third-party sources stay, so only the changed runtime files are rebuilt.
PATCH_SUM="$(shasum -a 256 "$W/tekken_nfs_probe.patch" | cut -d' ' -f1)"
if [ -z "${FRESH_TEKKEN:-}" ] && [ "$(cat "$W/tekken/.nfs_patch_sha" 2>/dev/null)" != "$PATCH_SUM" ]; then
  echo "the NFS patch changed: re-applying it"
  git -C "$W/tekken" checkout -q -f "$TEKKEN_COMMIT"
  git -C "$W/tekken" clean -fdq -e build-mac -e third_party -e .nfs_patch_sha
  git -C "$W/tekken" apply --ignore-whitespace "$W/tekken_nfs_probe.patch"
fi
echo "$PATCH_SUM" > "$W/tekken/.nfs_patch_sha"
[ -d "$W/tekken/third_party/ZArchive" ] || (cd "$W/tekken" && python3 tools/setup_deps.py)
if [ ! -d "$W/h264bsd/.git" ]; then
  git clone https://github.com/oneam/h264bsd.git "$W/h264bsd"
  git -C "$W/h264bsd" checkout -q "$H264_COMMIT"
fi

BUILD="$W/tekken/build-mac"
CMAKE_ARGS=(-G Ninja -DCMAKE_BUILD_TYPE=Release -DNFS_PROBE=ON
            -DVulkan_MoltenVK_LIBRARY="$VULKAN_SDK/lib/libMoltenVK.dylib"
            -DSHADERC_LIBRARY="$SHADERC_LIB" -DCMAKE_CXX_FLAGS="-I$SHADERC_INC"
            -DCMAKE_PREFIX_PATH="$(brew --prefix)")

say "Tools: recompiler + .wua extractor"
cmake -S "$W/tekken" -B "$BUILD" "${CMAKE_ARGS[@]}"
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
if [ ! -f "$GEN/sources.cmake" ]; then
  "$BUILD/recomp/cafe-recomp" "$RPX" "$GEN" --any-rpx
fi

say "Game program (this is the long step: ~370 MB of generated C++)"
cmake -S "$W/tekken" -B "$BUILD" "${CMAKE_ARGS[@]}" -DTTT2_GENERATED_DIR="$GEN"
time cmake --build "$BUILD" --target ttt2 -j "$JOBS"
ls -la "$BUILD/ttt2"
# remember where the game is for run_wiiu.sh
if [ -n "$GAME" ]; then printf '%s\n' "$(cd "$(dirname "$GAME")" && pwd)/$(basename "$GAME")" > "$GW/game_path.txt"; fi
say "Done. Build the app: mac/launcher/build.sh   (or play from Terminal: mac/run_wiiu.sh)"
