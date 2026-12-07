#!/bin/bash
# Builds "Zen Installer.app" (SwiftUI, macOS 13+) next to Install.command. Install.command runs this.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
SRC="$ROOT/tools/installer/ZenInstaller.swift"
APP="${1:-$ROOT/Zen Installer.app}"
command -v swiftc >/dev/null 2>&1 || { echo "ERROR: swiftc not found: install Apple's Command Line Tools (xcode-select --install)" >&2; exit 1; }
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
ARGS=(-O -parse-as-library -target arm64-apple-macos13)
SDK="$(xcrun --show-sdk-path 2>/dev/null || true)"; [ -n "$SDK" ] && ARGS+=(-sdk "$SDK")
echo "Compiling Zen Installer..."
swiftc "${ARGS[@]}" "$SRC" -o "$APP/Contents/MacOS/ZenInstaller"
printf '%s\n' "$ROOT" > "$APP/Contents/Resources/repo_root.txt"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key><string>ZenInstaller</string>
    <key>CFBundleIdentifier</key><string>recomp.zen.installer</string>
    <key>CFBundleName</key><string>Zen Installer</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>0.1</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST
xattr -dr com.apple.quarantine "$APP" 2>/dev/null || true
codesign --force --sign - "$APP" >/dev/null 2>&1 || true
echo "Built: $APP"
