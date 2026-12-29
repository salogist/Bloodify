#!/usr/bin/env bash
# Builds a standalone ad-hoc signed macOS Bloodify.app bundle.
# Usage: scripts/bundle-macos.sh [BINARY_PATH] [OUT_APP_PATH]
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BIN="${1:-$ROOT/bloodify}"
APP="${2:-$ROOT/build/Bloodify.app}"
ICON="$ROOT/assets/Bloodify.icns"

if [[ ! -x "$BIN" ]]; then
    echo "error: binary not found or not executable: $BIN" >&2
    echo "hint: run 'blood build bloodify.main -o bloodify' first" >&2
    exit 1
fi

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Bloodify"
chmod +x "$APP/Contents/MacOS/Bloodify"

if [[ -f "$ICON" ]]; then
    cp "$ICON" "$APP/Contents/Resources/Bloodify.icns"
fi

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>Bloodify</string>
    <key>CFBundleIconFile</key>
    <string>Bloodify</string>
    <key>CFBundleIdentifier</key>
    <string>dev.bloodify.player</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>Bloodify</string>
    <key>CFBundleDisplayName</key>
    <string>Bloodify</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>0.2.0</string>
    <key>CFBundleVersion</key>
    <string>2</string>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.music</string>
    <key>LSMinimumSystemVersion</key>
    <string>15.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
    <key>CFBundleDocumentTypes</key>
    <array>
        <dict>
            <key>CFBundleTypeName</key>
            <string>Audio File</string>
            <key>CFBundleTypeRole</key>
            <string>Viewer</string>
            <key>LSHandlerRank</key>
            <string>Alternate</string>
            <key>CFBundleTypeExtensions</key>
            <array>
                <string>mp3</string>
                <string>m4a</string>
                <string>aac</string>
                <string>wav</string>
                <string>aiff</string>
                <string>aif</string>
                <string>flac</string>
                <string>caf</string>
            </array>
        </dict>
    </array>
</dict>
</plist>
PLIST

if command -v codesign >/dev/null 2>&1; then
    codesign --force --sign - "$APP"
fi

echo "Bundled $APP"
