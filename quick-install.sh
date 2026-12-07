#!/bin/bash
# Zen Recomp one-line installer. Paste in Terminal:
#
#   curl -fsSL https://raw.githubusercontent.com/Zen-recomp/Need.for.Speed.Most.Wanted.U-Zen/main/quick-install.sh | bash
#
# With your game file, so the installer starts with it already picked:
#
#   curl -fsSL https://raw.githubusercontent.com/Zen-recomp/Need.for.Speed.Most.Wanted.U-Zen/main/quick-install.sh | bash -s -- ~/Downloads/nfsmwu.wua
#
# What it does: checks the Mac, installs Apple's Command Line Tools and Homebrew if they are missing (both
# ask you first), downloads this project to ~/Need.for.Speed.Most.Wanted.U-Zen (or updates it), builds the
# Zen Installer app there and opens it. The Zen Installer then builds the game from your own copy.
# Run it again at any time to update. ZEN_DIR=/other/folder to put the project somewhere else.
#
# Everything is inside main(), which runs on the last line: piped into bash, nothing runs until the whole
# script has been downloaded.

main() {
  set -euo pipefail
  local REPO="https://github.com/Zen-recomp/Need.for.Speed.Most.Wanted.U-Zen.git"
  local DIR="${ZEN_DIR:-$HOME/Need.for.Speed.Most.Wanted.U-Zen}"
  local GAME="${1:-}"
  say() { printf '\n\033[1m==> %s\033[0m\n' "$*"; }
  die() { printf '\n\033[31mError:\033[0m %s\n' "$*" >&2; exit 1; }

  say "Checking this Mac"
  [ "$(uname -s)" = Darwin ] || die "this needs macOS."
  [ "$(uname -m)" = arm64 ] || die "this needs a Mac with Apple silicon (M1 or newer)."
  local major; major="$(sw_vers -productVersion | cut -d. -f1)"
  [ "$major" -ge 13 ] || die "this needs macOS 13 or newer (this Mac has $(sw_vers -productVersion))."
  if [ -n "$GAME" ]; then
    GAME="${GAME/#\~/$HOME}"
    [ -e "$GAME" ] || die "game not found: $GAME"
    GAME="$(cd "$(dirname "$GAME")" && pwd)/$(basename "$GAME")"
  fi
  echo "OK: $(sw_vers -productName) $(sw_vers -productVersion), $(sysctl -n machdep.cpu.brand_string)"

  # Apple's Command Line Tools: compilers, git, swiftc.
  # (/usr/bin/swiftc is only a stub when they are missing: ask xcode-select and xcrun instead)
  have_clt() { xcode-select -p >/dev/null 2>&1 && xcrun --find swiftc >/dev/null 2>&1; }
  if ! have_clt; then
    say "Installing Apple's Command Line Tools"
    echo "A window asks to install them: click Install and agree. This script waits until they are in."
    xcode-select --install >/dev/null 2>&1 || true
    local waited=0
    until have_clt; do
      sleep 10; waited=$((waited + 10))
      [ "$waited" -lt 3600 ] || die "the Command Line Tools did not finish installing. Install them, then run this again."
    done
    echo "Command Line Tools installed."
  fi

  # Homebrew: the build gets its tools (cmake, ninja, Vulkan...) from it; they are removed again after the build.
  local b
  for b in /opt/homebrew/bin/brew /usr/local/bin/brew; do [ -x "$b" ] && eval "$("$b" shellenv)" && break; done
  if ! command -v brew >/dev/null 2>&1; then
    say "Installing Homebrew (https://brew.sh)"
    echo "It asks for your Mac password (nothing shows while you type) and to press Return."
    [ -r /dev/tty ] || die "Homebrew needs a Terminal window to ask for your password: run this line in Terminal."
    /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)" < /dev/tty
    for b in /opt/homebrew/bin/brew /usr/local/bin/brew; do [ -x "$b" ] && eval "$("$b" shellenv)" && break; done
    command -v brew >/dev/null 2>&1 || die "Homebrew did not install. See https://brew.sh, then run this again."
  fi

  say "Getting Zen Recomp"
  if [ -d "$DIR/.git" ]; then
    echo "Updating $DIR"
    git -C "$DIR" pull --ff-only -q < /dev/null || echo "(could not update: keeping the copy you have)"
  elif [ -e "$DIR/mac/setup_wiiu.sh" ]; then
    echo "Using the copy in $DIR"
  else
    [ ! -e "$DIR" ] || die "$DIR already exists and is not Zen Recomp: move it, or set ZEN_DIR=/other/folder."
    git clone --depth 1 -q "$REPO" "$DIR" < /dev/null
    echo "Downloaded to $DIR"
  fi

  say "Building the Zen Installer"
  bash "$DIR/tools/installer/build.sh" < /dev/null

  say "Opening the Zen Installer"
  if [ -n "$GAME" ]; then
    open "$DIR/Zen Installer.app" --args --game "$GAME"
  else
    open "$DIR/Zen Installer.app"
  fi
  echo "Pick your game in the Zen Installer (if it is not picked already) and click Build."
  echo "Keep $DIR where it is: the game runs from it. You can close this Terminal window."
}

main "$@"
