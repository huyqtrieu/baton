#!/bin/sh
# Builds dist/Baton.app around an already built bin/baton. Signed for this Mac only.
set -eu

root=$(cd "$(dirname "$0")/.." && pwd)
helper="$root/bin/baton"
app="$root/dist/Baton.app"

if [ ! -x "$helper" ]; then
    echo "Missing $helper. Build the core first: make core" >&2
    exit 1
fi

version=$(sed -n 's/^ *version: *"\([^"]*\)".*/\1/p' "$root/core/package.blood" | head -n 1)
if [ -z "$version" ]; then
    echo "No version found in $root/core/package.blood" >&2
    exit 1
fi

swift build -c release --package-path "$root/app" --product Baton
built=$(swift build -c release --package-path "$root/app" --product Baton --show-bin-path)

rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Helpers"
cp "$built/Baton" "$app/Contents/MacOS/Baton"
cp "$helper" "$app/Contents/Helpers/baton"
mkdir -p "$app/Contents/Resources"
cp "$root/app/Resources/Baton.icns" "$app/Contents/Resources/Baton.icns"

cat > "$app/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key><string>vi</string>
    <key>CFBundleLocalizations</key><array><string>vi</string></array>
    <key>CFBundleExecutable</key><string>Baton</string>
    <key>CFBundleIconFile</key><string>Baton</string>
    <key>CFBundleIdentifier</key><string>local.baton.app</string>
    <key>CFBundleName</key><string>Baton</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$version</string>
    <key>CFBundleVersion</key><string>$version</string>
    <key>LSMinimumSystemVersion</key><string>26.0</string>
    <key>LSUIElement</key><true/>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSPrincipalClass</key><string>NSApplication</string>
</dict>
</plist>
EOF

plutil -lint -s "$app/Contents/Info.plist"
codesign --force -s - "$app/Contents/Helpers/baton"
codesign --force -s - "$app"
codesign --verify --strict --deep "$app"
echo "$app"
