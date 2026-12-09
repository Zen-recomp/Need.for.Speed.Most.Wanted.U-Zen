#!/bin/bash
# Frees the space the build used once the game is installed. The game keeps working. The installer runs it with
# --all after every successful build.
#   mac/cleanup_build.sh         build files only (the translated C++ and the compiler's files, about 600 MB)
#   mac/cleanup_build.sh --all   also what mac/setup_wiiu.sh installed (game_wiiu/installed_by_setup.txt): Homebrew's
#                                cmake, ninja, pkgconf, zstd, and - once the app carries its own copies of the
#                                libraries - Homebrew's sdl3, shaderc, vulkan-loader, molten-vk (and LunarG's
#                                Vulkan SDK, about 2.6 GB, on Macs set up before 2026-12-09).
#                                Tools that were on the Mac before the setup are never removed.
# NFS_CLEAN_ALL=1 also removes those tools when the list is missing (Macs set up before the list existed).
# NFS_APP=/path/to/NFS\ Most\ Wanted.app if the app is not in ~/Applications or /Applications.
# To build again later, run the installer or mac/setup_wiiu.sh: it puts everything back.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
MODE="${1:-}"
B="$ROOT/tools/wiiu/tekken/build-mac"
LIST="$ROOT/game_wiiu/installed_by_setup.txt"
[ -x "$B/ttt2" ] || { echo "No built game in $B: nothing to clean (build it first)." >&2; exit 1; }
before=$(du -sk "$ROOT" | cut -f1)
rm -rf "$ROOT/game_wiiu/gen"                                                        # the translated C++
rm -rf "$B/CMakeFiles" "$B/runtime" "$B/recomp" "$B/.ninja_log" "$B/.ninja_deps"   # compiler files
find "$B" -maxdepth 1 -name '*.a' -delete
after=$(du -sk "$ROOT" | cut -f1)
echo "Freed $(( (before - after) / 1024 )) MB of build files."
[ "$MODE" = "--all" ] || exit 0

touch "$LIST"
if [ "${NFS_CLEAN_ALL:-0}" = 1 ]; then
  for t in brew:cmake brew:ninja brew:pkgconf brew:zstd brew:sdl3 brew:shaderc; do grep -qxF "$t" "$LIST" || echo "$t" >> "$LIST"; done
  for d in "$HOME"/VulkanSDK/*/; do [ -d "$d" ] && { grep -qxF "vulkansdk:${d%/}" "$LIST" || echo "vulkansdk:${d%/}" >> "$LIST"; }; done
fi
for b in /opt/homebrew/bin/brew /usr/local/bin/brew; do [ -x "$b" ] && eval "$("$b" shellenv)" && break; done
remove_brew() {  # remove_brew name: only if the setup installed it; drop it from the list
  command -v brew >/dev/null || return 0
  if brew list --formula "$1" >/dev/null 2>&1; then
    brew uninstall --ignore-dependencies "$1" >/dev/null 2>&1 || brew uninstall "$1" >/dev/null 2>&1 || return 0
    echo "Removed $1"
  fi
  grep -vxF "brew:$1" "$LIST" > "$LIST.tmp" || true; mv "$LIST.tmp" "$LIST"
}
# Build tools: never needed to play.
# (spirv-cross: Homebrew's, on Macs set up on 2026-12-09)
for f in cmake ninja pkgconf zstd python vulkan-headers spirv-cross; do grep -qxF "brew:$f" "$LIST" && remove_brew "$f"; done

# Run-time libraries: only once the app has its own copies of every library its game needs.
APP="${NFS_APP:-}"
if [ -z "$APP" ]; then
  for a in "$HOME/Applications/NFS Most Wanted.app" "/Applications/NFS Most Wanted.app"; do [ -d "$a" ] && { APP="$a"; break; }; done
fi
FW="$APP/Contents/Frameworks"
ok=1
RES="$APP/Contents/Resources"
if [ -z "$APP" ] || [ ! -f "$RES/libs.complete" ] || [ ! -f "$RES/MoltenVK_icd.json" ] || [ ! -f "$FW/libMoltenVK.dylib" ]; then ok=0
else
  for dep in $(otool -L "$APP/Contents/MacOS/ttt2" | awk 'NR>1 {print $1}' | grep -v -E '^(/usr/lib|/System)/'); do
    [ -f "$FW/$(basename "$dep")" ] || { echo "Not in the app: $dep"; ok=0; }
  done
fi
if [ "$ok" = 1 ]; then
  for f in sdl3 shaderc vulkan-loader molten-vk; do grep -qxF "brew:$f" "$LIST" && remove_brew "$f"; done
  { grep '^vulkansdk:' "$LIST" || true; } | cut -d: -f2- | while read -r d; do
    case "$d" in "$HOME"/VulkanSDK/*) rm -rf "$d"; echo "Removed the Vulkan SDK ($d)";; esac
  done
  grep -v '^vulkansdk:' "$LIST" > "$LIST.tmp" || true; mv "$LIST.tmp" "$LIST"
  rm -f "$HOME/VulkanSDK/.DS_Store"; rmdir "$HOME/VulkanSDK" 2>/dev/null || true
  command -v brew >/dev/null && brew autoremove >/dev/null 2>&1 || true
else
  echo "Kept the Vulkan SDK and sdl3: the app does not carry its own libraries (run mac/launcher/build.sh)."
fi
command -v brew >/dev/null && brew cleanup -s >/dev/null 2>&1 || true
echo "Clean-up done."
