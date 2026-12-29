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
# Quick update: when only the launcher, the run script or the docs changed (same runtime, same build), steps 3-5
# become "rebuild the launcher inside the existing app" (about a minute). Anything else: the full clean build.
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

say "Checking what changed"
REPO="${NFS_REPO_URL:-https://github.com/Zen-recomp/Need.for.Speed.Most.Wanted.U-Zen.git}"
UNFINISHED="$GW/update_unfinished"  # there from the download until the new app is in place
# A folder from the ZIP has no .git: the files themselves are compared, and with this update it gets one.
ZIP=0; G=(git -C "$ROOT")
if [ ! -e "$ROOT/.git" ]; then
  ZIP=1; NEWGIT="$GW/update_new.git"; rm -rf "$NEWGIT"
  G=(git --git-dir="$NEWGIT" --work-tree="$ROOT" -c core.fileMode=false -c core.autocrlf=false)
  "${G[@]}" init -q
  "${G[@]}" remote add origin "$REPO"
fi
if [ "$ZIP" = 1 ]; then "${G[@]}" fetch -q --depth 1 origin main; else "${G[@]}" fetch -q origin main; fi \
  || die "could not download the update (internet connection?)"
if [ "$ZIP" = 1 ]; then "${G[@]}" read-tree FETCH_HEAD; OLD=zip; else OLD="$(git -C "$ROOT" rev-parse HEAD 2>/dev/null || echo none)"; fi
[ -n "$APP" ] || APP="$HOME/Applications/NFS Most Wanted.app"
[ ! "$APP/Contents/MacOS/ttt2" -nt "$UNFINISHED" ] || rm -f "$UNFINISHED"  # the installer built the app since then
[ ! -f "$UNFINISHED" ] || OLD="$(cat "$UNFINISHED")"  # the last update stopped: compare with what the app was built from
# Files whose change never needs the game rebuilt (the runtime pin tools/wiiu/runtime_commit.txt is not one of them).
quick_ok() {
  case "$1" in
    mac/launcher/NFSLauncher.swift|mac/launcher/ZenLogo.png|mac/launcher/AppIcon.icns|mac/launcher/AppIcon_1024.png) ;;
    mac/run_wiiu.sh|mac/update.sh|quick-install.sh|README.md|LICENSE|LICENSES/*|*.md|docs/*|.github/*|tools/installer/*) ;;
    .recomp.json|.gitignore|.gitattributes|Install.command|tools/release/*) ;;
    *) return 1 ;;
  esac
}
MODE=full
# (Any commit this copy has, also one GitHub's history no longer holds after a rewrite: the diff is still exact.)
changed() { if [ "$OLD" = zip ]; then ( cd "$ROOT" && "${G[@]}" diff --name-only ); else "${G[@]}" diff --name-only "$OLD" FETCH_HEAD; fi; }
if { { [ "$OLD" = zip ] && [ "$ZIP" = 1 ] && [ ! -f "$UNFINISHED" ]; } || "${G[@]}" cat-file -e "$OLD^{commit}" 2>/dev/null; } \
   && [ -x "$APP/Contents/MacOS/ttt2" ] && [ -f "$APP/Contents/MacOS/NFSLauncher" ] && command -v swiftc >/dev/null; then
  MODE=quick
  while IFS= read -r f; do [ -z "$f" ] || quick_ok "$f" || { MODE=full; echo "Needs a full build: $f changed"; break; }; done \
    < <(changed)
fi
GAME="$(tr -d '\r\n' < "$GW/game_path.txt" 2>/dev/null || true)"
if [ "$MODE" = full ]; then
  [ -n "$GAME" ] && [ -e "$GAME" ] || die "your game file was not found (game_wiiu/game_path.txt: '${GAME:-empty}'). Put it back, or run the Zen Installer again."
fi
if [ "$MODE" = quick ]; then STEPS=3; echo "Quick update: the game itself is unchanged, only the launcher is rebuilt."
else echo "Full update: the game is rebuilt from your copy (20-40 minutes)."; fi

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

step "Installing the newest release"
printf '%s\n' "$OLD" > "$UNFINISHED"
if [ "$ZIP" = 1 ]; then
  "${G[@]}" reset -q --hard FETCH_HEAD
  mv "$NEWGIT" "$ROOT/.git"; rm -rf "$GW/update.git"  # (update.git: the launcher's, for looking)
  git -C "$ROOT" config --unset core.worktree 2>/dev/null || true  # the folder may be moved later
fi
git -C "$ROOT" checkout -q -B main FETCH_HEAD
git -C "$ROOT" branch -q -u origin/main main 2>/dev/null || true
git -C "$ROOT" reset -q --hard FETCH_HEAD
echo "Updated ${OLD:0:7} -> $(git -C "$ROOT" log --oneline -1)"

if [ "$MODE" = quick ]; then
  step "Rebuilding the launcher (the game stays as it is)"
  L="$ROOT/mac/launcher"; T="$(mktemp -d)"
  SDK="$(xcrun --show-sdk-path 2>/dev/null || true)"
  if swiftc -O -parse-as-library -target "${NFS_SWIFT_TARGET:-arm64-apple-macos13}" ${SDK:+-sdk "$SDK"} \
       "$L/NFSLauncher.swift" -o "$T/NFSLauncher" >> "$BUILD_LOG" 2>&1; then
    mv -f "$T/NFSLauncher" "$APP/Contents/MacOS/NFSLauncher"
    [ -f "$L/ZenLogo.png" ] && cp -f "$L/ZenLogo.png" "$APP/Contents/Resources/ZenLogo.png"
    [ -f "$L/AppIcon.icns" ] && cp -f "$L/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
    printf '%s\n' "$ROOT" > "$APP/Contents/Resources/repo_root.txt"
    xattr -dr com.apple.quarantine "$APP" 2>/dev/null || true
    codesign --force --sign - "$APP" >> "$BUILD_LOG" 2>&1 || true
    touch "$APP"
    rm -rf "$T" "$UNFINISHED"
    say "Update finished: $(git -C "$ROOT" log --oneline -1)"
    open "$APP" 2>/dev/null || true
    echo "You can close this window."
    exit 0
  fi
  rm -rf "$T"
  echo "The launcher did not compile: doing the full update instead."; MODE=full; STEPS=$((STEP + 4))
fi

step "Removing the old build"
rm -rf "$GW/gen" "$ROOT/tools/wiiu/tekken/build-mac"
echo "Done (kept: your save, settings, game files)."

step "Building from your game (the long step: 20-40 minutes; the Mac gets warm, that is normal)"
bash "$ROOT/mac/setup_wiiu.sh" "$GAME" 2>&1 | progress || die "the build stopped: see game_wiiu/logs/update_build.log"

step "Making the app"
bash "$ROOT/mac/launcher/build.sh" "$APP" >> "$BUILD_LOG" 2>&1 || die "making the app failed: see game_wiiu/logs/update_build.log"
rm -f "$UNFINISHED"

step "Freeing the build files"
NFS_APP="$APP" bash "$ROOT/mac/cleanup_build.sh" --all 2>&1 | grep -E "^(Freed|Removed)" || true

say "Update finished: $(git -C "$ROOT" log --oneline -1)"
open "$APP" 2>/dev/null || true
echo "You can close this window."
