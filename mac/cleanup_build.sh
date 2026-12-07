#!/bin/bash
# Frees the space the build used once the game is installed (about 600 MB), and with --tools also
# uninstalls the Homebrew build tools (cmake, ninja, pkgconf, zstd). The game keeps working: it needs
# only the app, this folder's game_wiiu/ and tools/wiiu/tekken/build-mac/ttt2, your game file, the
# Vulkan SDK in ~/VulkanSDK and Homebrew's sdl3. To build again later, run the installer or
# mac/setup_wiiu.sh: it puts everything back (the tools are reinstalled, the code is translated again).
#   mac/cleanup_build.sh [--tools]
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
B="$ROOT/tools/wiiu/tekken/build-mac"
[ -x "$B/ttt2" ] || { echo "No built game in $B: nothing to clean (build it first)." >&2; exit 1; }
before=$(du -sk "$ROOT" | cut -f1)
rm -rf "$ROOT/game_wiiu/gen"                                  # the translated C++ (made again from your game)
rm -rf "$B/CMakeFiles" "$B/runtime" "$B/recomp" "$B/.ninja_log" "$B/.ninja_deps"   # object files
find "$B" -maxdepth 1 -name '*.a' -delete
after=$(du -sk "$ROOT" | cut -f1)
echo "Freed $(( (before - after) / 1024 )) MB of build files."
if [ "${1:-}" = "--tools" ]; then
  for b in /opt/homebrew/bin/brew /usr/local/bin/brew; do [ -x "$b" ] && eval "$("$b" shellenv)" && break; done
  if command -v brew >/dev/null; then
    for f in cmake ninja pkgconf zstd; do brew list --formula "$f" >/dev/null 2>&1 && brew uninstall "$f" || true; done
    brew autoremove || true
    echo "Build tools removed (sdl3 is kept: the game needs it)."
  fi
fi
