#!/bin/bash
# Builds the single-page SwiftUI launcher bundle "NFS Most Wanted.app" (macOS 13+, no Xcode project).
#
# Usage:
#   mac/launcher/build.sh [dest_dir_or_bundle.app]
#
# Examples:
#   mac/launcher/build.sh                           # -> ~/Applications/NFS Most Wanted.app
#   mac/launcher/build.sh "$HOME/Desktop"           # -> ~/Desktop/NFS Most Wanted.app
#   mac/launcher/build.sh "/Applications/NFS Most Wanted.app"
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
SRC="$SCRIPT_DIR/NFSLauncher.swift"
BUILD_DIR="${NFS_BUILD:-build-mac}"
TTT2_SRC="$ROOT/tools/wiiu/tekken/$BUILD_DIR/ttt2"
SWIFT_TARGET="${NFS_SWIFT_TARGET:-arm64-apple-macos13}"

DEST="${1:-$HOME/Applications}"
case "$DEST" in
  -h|--help)
    sed -n '2,10p' "$0"
    exit 0
    ;;
  *.app)
    APP="$DEST"
    ;;
  *)
    APP="${DEST%/}/NFS Most Wanted.app"
    ;;
esac

command -v swiftc >/dev/null 2>&1 || {
  echo "ERROR: swiftc not found (install Xcode Command Line Tools: xcode-select --install)" >&2
  exit 1
}
[ -f "$SRC" ] || {
  echo "ERROR: launcher source not found: $SRC" >&2
  exit 1
}
[ -x "$TTT2_SRC" ] || {
  echo "ERROR: ttt2 binary not found at $TTT2_SRC (build it first with mac/setup_wiiu.sh)" >&2
  exit 1
}
# Refuse to replace the bundle while the launcher or game is running from inside it.
if command -v pgrep >/dev/null 2>&1 && pgrep -f "$APP/Contents/MacOS/" >/dev/null 2>&1; then
  echo "ERROR: $APP (or its bundled ttt2) is currently running; quit it before rebuilding." >&2
  exit 1
fi
# Start from an empty bundle: files left by the old AppleScript/make_app.sh app (Contents/MacOS/launcher, an applet)
# break the bundle signature (2026-12-07). The old "NFS Settings.app" next to it is replaced by this one too.
case "$APP" in *.app) rm -rf "$APP" "$(dirname "$APP")/NFS Settings.app" ;; esac

CONTENTS="$APP/Contents"
MACOS_DIR="$CONTENTS/MacOS"
RES_DIR="$CONTENTS/Resources"
mkdir -p "$MACOS_DIR" "$RES_DIR"

# 1. Compile the SwiftUI launcher into Contents/MacOS/NFSLauncher.
SWIFTC_ARGS=(-O -parse-as-library -target "$SWIFT_TARGET")
SDK_PATH="$(xcrun --show-sdk-path 2>/dev/null || true)"
if [ -n "$SDK_PATH" ]; then
  SWIFTC_ARGS+=(-sdk "$SDK_PATH")
fi

echo "Compiling NFSLauncher ($SWIFT_TARGET)..."
rm -f "$MACOS_DIR/NFSLauncher"
swiftc "${SWIFTC_ARGS[@]}" "$SRC" -o "$MACOS_DIR/NFSLauncher"
chmod +x "$MACOS_DIR/NFSLauncher"

# 2. Copy the real Mach-O game binary into Contents/MacOS/ttt2 (APFS CoW clone) and record its source stamp.
#    Keeping ttt2 inside the bundle ensures macOS Game Mode (gamepolicyd) sees our bundle metadata.
rm -f "$MACOS_DIR/ttt2"
cp -c "$TTT2_SRC" "$MACOS_DIR/ttt2" 2>/dev/null || cp -f "$TTT2_SRC" "$MACOS_DIR/ttt2"
chmod +x "$MACOS_DIR/ttt2"
printf '%s' "$(stat -f '%m %z' "$TTT2_SRC") $TTT2_SRC" > "$RES_DIR/ttt2.src-stamp"

# 2b. Carry the run-time libraries inside the app (Contents/Frameworks): the Vulkan loader, MoltenVK (Vulkan on Metal),
#     shaderc and SDL3. ttt2 looks there first (rpath), so the game keeps running after the Vulkan SDK and Homebrew's
#     sdl3 are removed (mac/cleanup_build.sh --all). All four allow this (Apache 2.0 / zlib licences).
if [ -z "${VULKAN_SDK:-}" ]; then
  VK_SETUP="$(ls -d "$HOME"/VulkanSDK/*/setup-env.sh 2>/dev/null | sort -V | tail -1 || true)"
  # shellcheck disable=SC1090
  [ -n "$VK_SETUP" ] && { set +u; source "$VK_SETUP" >/dev/null; set -u; }
fi
# non-interactive shells (ssh, the installer) do not load the Homebrew PATH
for b in /opt/homebrew/bin/brew /usr/local/bin/brew; do [ -x "$b" ] && eval "$("$b" shellenv)" && break; done
BREW_PREFIX="$( (command -v brew >/dev/null && brew --prefix) 2>/dev/null || true)"
FW_DIR="$CONTENTS/Frameworks"
mkdir -p "$FW_DIR"
BUNDLED=1
for dep in $(otool -L "$MACOS_DIR/ttt2" | awk 'NR>1 {print $1}' | grep -v -E '^(/usr/lib|/System)/'); do
  leaf="$(basename "$dep")"
  src=""
  case "$dep" in
    @rpath/*)
      for d in "${VULKAN_SDK:-/nonexistent}/lib" "$BREW_PREFIX/opt/shaderc/lib" "$BREW_PREFIX/lib"; do
        [ -f "$d/$leaf" ] && { src="$d/$leaf"; break; }
      done ;;
    *) src="$dep" ;;
  esac
  if [ -z "$src" ] || [ ! -f "$src" ]; then echo "WARNING: $dep not found; the app will need it installed" >&2; BUNDLED=0; continue; fi
  cp -L "$src" "$FW_DIR/$leaf"
  case "$dep" in @rpath/*) ;; *) install_name_tool -change "$dep" "@rpath/$leaf" "$MACOS_DIR/ttt2" ;; esac
done
# MoltenVK: the Vulkan SDK's, else Homebrew's molten-vk.
MVK_DIR="${VULKAN_SDK:-/nonexistent}"
MVK_JSON="$MVK_DIR/share/vulkan/icd.d/MoltenVK_icd.json"
if [ ! -f "$MVK_JSON" ] && [ -n "$BREW_PREFIX" ] && [ -d "$BREW_PREFIX/opt/molten-vk" ]; then
  MVK_DIR="$BREW_PREFIX/opt/molten-vk"
  MVK_JSON="$(find -L "$MVK_DIR" -name MoltenVK_icd.json 2>/dev/null | head -1)"
fi
if [ -f "$MVK_JSON" ] && [ -f "$MVK_DIR/lib/libMoltenVK.dylib" ]; then
  cp -L "$MVK_DIR/lib/libMoltenVK.dylib" "$FW_DIR/libMoltenVK.dylib"
  # The manifest goes to Resources (only code may sit in Frameworks, or the app cannot be signed).
  sed -E 's#"library_path"[[:space:]]*:[[:space:]]*"[^"]*"#"library_path": "../Frameworks/libMoltenVK.dylib"#' "$MVK_JSON" > "$RES_DIR/MoltenVK_icd.json"
else
  echo "WARNING: MoltenVK not found; the app will need it installed (brew install molten-vk)" >&2; BUNDLED=0
fi
install_name_tool -add_rpath "@executable_path/../Frameworks" "$MACOS_DIR/ttt2" 2>/dev/null || true
rm -f "$FW_DIR/.complete"
[ "$BUNDLED" = 1 ] && touch "$RES_DIR/libs.complete" || rm -f "$RES_DIR/libs.complete"
echo "Libraries in the app: $(ls "$FW_DIR" | grep -c dylib) ($(du -sh "$FW_DIR" | cut -f1))"

# 3. Bake the repository root path into Contents/Resources/repo_root.txt.
printf '%s\n' "$ROOT" > "$RES_DIR/repo_root.txt"

# 4. Optional app icon if present (mac/make_app.sh currently uses none).
ICON_PLIST_ENTRY=""
[ -f "$SCRIPT_DIR/ZenLogo.png" ] && cp -f "$SCRIPT_DIR/ZenLogo.png" "$RES_DIR/ZenLogo.png"  # (Zen Recomp logo, header)
if [ -f "$SCRIPT_DIR/AppIcon.icns" ]; then
  cp -f "$SCRIPT_DIR/AppIcon.icns" "$RES_DIR/AppIcon.icns"
  ICON_PLIST_ENTRY=$'    <key>CFBundleIconFile</key>\n    <string>AppIcon</string>\n'
fi

# 5. Write Info.plist with Apple Game Mode + Retina + macOS 13+ metadata.
cat > "$CONTENTS/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleDisplayName</key>
    <string>NFS Most Wanted</string>
    <key>CFBundleExecutable</key>
    <string>NFSLauncher</string>
${ICON_PLIST_ENTRY}    <key>CFBundleIdentifier</key>
    <string>recomp.zen.nfsmwu</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>NFS Most Wanted</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.racing-games</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>GCSupportsGameMode</key>
    <true/>
    <key>LSSupportsGameMode</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSSupportsAutomaticGraphicsSwitching</key>
    <false/>
</dict>
</plist>
PLIST

if command -v plutil >/dev/null 2>&1; then
  plutil -lint "$CONTENTS/Info.plist"
fi

# 6. Clear quarantine, ad-hoc sign nested ttt2 first then the whole bundle last, and register with LaunchServices.
xattr -dr com.apple.quarantine "$APP" 2>/dev/null || true
if command -v codesign >/dev/null 2>&1; then
  for lib in "$FW_DIR"/*.dylib; do [ -f "$lib" ] && codesign --force --sign - "$lib"; done
  codesign --force --sign - "$MACOS_DIR/ttt2"
  codesign --force --sign - "$APP"
fi

LSREG="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
if [ -x "$LSREG" ]; then
  "$LSREG" -f "$APP"
fi

echo "Built: $APP"
echo "  Launcher: $MACOS_DIR/NFSLauncher"
echo "  Binary:   $MACOS_DIR/ttt2 (from $TTT2_SRC)"
echo "  Repo:     $ROOT (baked into Contents/Resources/repo_root.txt)"
echo "  Logs:     $ROOT/game_wiiu/logs/play.log"
echo "Launch with: open \"$APP\""
