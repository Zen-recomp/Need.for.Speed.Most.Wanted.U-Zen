#!/bin/bash
# Clean update to the newest Zen Recomp release, started by the launcher's "Update" button (or by hand):
#
#   mac/update.sh ["/Applications/NFS Most Wanted.app"]
#
#   1. backs up the saved game (~/Documents/NFS Most Wanted Saves/<date> before update)
#   2. downloads the newest release (git: this folder becomes exactly origin/main; your game_wiiu/ folder with the
#      save, settings and the game's files is not part of git and stays)
#   3. deletes the old build (game_wiiu/gen and tools/wiiu/tekken/build-mac) for a clean build
#   4. builds again from your own game (the .wua in game_wiiu/game_path.txt): 20-40 minutes on an M1
#   5. rebuilds the app, frees the build files like the installer does, and opens the game's launcher
# The game is never downloaded: it is built from your copy, on this Mac.
set -euo pipefail
# ZEN_ROOT: the game folder when this script runs from elsewhere (the launcher runs the newest copy from GitHub).
ROOT="${ZEN_ROOT:-$(cd "$(dirname "$0")/.." && pwd)}"
APP="${1:-}"
GW="$ROOT/game_wiiu"
say() { printf '\n== %s\n' "$*"; }
die() { printf '\nERROR: %s\n' "$*" >&2; printf 'Your saved game is safe. Close this window when done.\n' >&2; exit 1; }
mkdir -p "$GW/logs" && exec > >(tee -a "$GW/logs/update.log") 2>&1  # (also kept in game_wiiu/logs/update.log)
echo "Update started $(date '+%Y-%m-%d %H:%M')"
BUILD_LOG="$GW/logs/update_build.log"; : > "$BUILD_LOG"
# Long steps: everything to update_build.log; on screen the headings and a bar for the compiler's [done/total] steps.
TTY=/dev/null; { : > /dev/tty; } 2>/dev/null && TTY=/dev/tty  # (no Terminal window, e.g. ssh: no bar)
progress() {
  awk -v logf="$BUILD_LOG" -v tty="$TTY" '
    { print >> logf; fflush(logf) }
    /^\[[0-9]+\/[0-9]+\]/ {
      split(substr($1, 2, length($1) - 2), a, "/"); n = a[1] + 0; t = a[2] + 0; if (t < 1) next
      w = 32; f = int(w * n / t); bar = ""
      for (i = 0; i < w; i++) bar = bar (i < f ? "#" : ".")
      printf "\r     [%s] %3d%%  %d of %d ", bar, int(100 * n / t), n, t > tty; fflush(tty); bar_on = 1; next
    }
    /^== / || /ERROR|error:|FAILED/ {
      if (bar_on) { printf "\n" > tty; bar_on = 0 }
      sub(/^== /, "   - "); print; fflush()
    }
    END { if (bar_on) printf "\n" > tty }'
}
STEP=0; STEPS=6
step() { STEP=$((STEP + 1)); printf '\n[%d/%d] %s\n' "$STEP" "$STEPS" "$*"; }
for b in /opt/homebrew/bin/brew /usr/local/bin/brew; do [ -x "$b" ] && eval "$("$b" shellenv)" && break; done

say "Waiting for the game to close"
for _ in $(seq 1 60); do pgrep -f "NFS Most Wanted.app/Contents/MacOS/ttt2" >/dev/null || pgrep -x ttt2 >/dev/null || break; sleep 1; done
pgrep -x ttt2 >/dev/null && die "the game is still running: quit it, then press Update again"

GAME="$(tr -d '\r\n' < "$GW/game_path.txt" 2>/dev/null || true)"
[ -n "$GAME" ] && [ -e "$GAME" ] || die "your game file was not found (game_wiiu/game_path.txt: '${GAME:-empty}'). Put it back, or run the Zen Installer again."

step "Backing up your saved game"
if [ -d "$GW/save" ] && [ -n "$(ls -A "$GW/save" 2>/dev/null)" ]; then
  B="$HOME/Documents/NFS Most Wanted Saves/$(date '+%Y-%m-%d %H.%M.%S') before update"
  if mkdir -p "$B" 2>/dev/null && cp -Rp "$GW/save/." "$B/" 2>/dev/null; then
    echo "Backed up to: $B"
  else
    B="$GW/save_backups/$(date '+%Y-%m-%d_%H.%M.%S')_before_update"; mkdir -p "$B"; cp -Rp "$GW/save/." "$B/"
    echo "Backed up to: $B"
  fi
else
  echo "No saved game yet."
fi

step "Downloading the newest release"
OLD="$(git -C "$ROOT" rev-parse --short HEAD 2>/dev/null || echo none)"
git -C "$ROOT" fetch -q origin main || die "could not download the update (internet connection?)"
git -C "$ROOT" checkout -q -B main FETCH_HEAD
git -C "$ROOT" branch -q -u origin/main main 2>/dev/null || true
git -C "$ROOT" reset -q --hard FETCH_HEAD
echo "Updated $OLD -> $(git -C "$ROOT" log --oneline -1)"

step "Removing the old build"
rm -rf "$GW/gen" "$ROOT/tools/wiiu/tekken/build-mac"
echo "Done (kept: your save, settings, game files)."

step "Building from your game (the long step: 20-40 minutes; the Mac gets warm, that is normal)"
bash "$ROOT/mac/setup_wiiu.sh" "$GAME" 2>&1 | progress || die "the build stopped: see game_wiiu/logs/update_build.log"

step "Making the app"
[ -n "$APP" ] || APP="$HOME/Applications/NFS Most Wanted.app"
bash "$ROOT/mac/launcher/build.sh" "$APP" >> "$BUILD_LOG" 2>&1 || die "making the app failed: see game_wiiu/logs/update_build.log"

step "Freeing the build files"
NFS_APP="$APP" bash "$ROOT/mac/cleanup_build.sh" --all 2>&1 | grep -E "^(Freed|Removed)" || true

say "Update finished: $(git -C "$ROOT" log --oneline -1)"
open "$APP" 2>/dev/null || true
echo "You can close this window."
