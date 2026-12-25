#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
swift build -c release
bundle="TreeMap.app/Contents"
mkdir -p "$bundle/MacOS" "$bundle/Resources" .build/AppIcon.iconset
cp .build/release/TreeMap "$bundle/MacOS/TreeMap"
swift Scripts/Icon.swift
iconutil -c icns .build/AppIcon.iconset -o "$bundle/Resources/AppIcon.icns"
cat > "$bundle/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>TreeMap</string>
<key>CFBundleDisplayName</key><string>TreeMap</string>
<key>CFBundleExecutable</key><string>TreeMap</string>
<key>CFBundleIdentifier</key><string>local.treemap.DiskTreeMap</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>NSHighResolutionCapable</key><true/>
<key>NSPrincipalClass</key><string>NSApplication</string>
<key>NSDocumentsFolderUsageDescription</key><string>Include local sizes of documents in your disk map.</string>
<key>NSDesktopFolderUsageDescription</key><string>Include local sizes of desktop items in your disk map.</string>
<key>NSDownloadsFolderUsageDescription</key><string>Include local sizes of downloads in your disk map.</string>
<key>NSRemovableVolumesUsageDescription</key><string>Measure local file sizes on the disk you select.</string>
</dict></plist>
PLIST
codesign --force --sign - TreeMap.app
