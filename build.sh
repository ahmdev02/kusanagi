#!/bin/zsh
# Rakit ulang Kusanagi.app ke dalam folder extension
set -e
R="${0:A:h}"; A="$R/extension/Kusanagi.app"; mkdir -p "$A/Contents/MacOS"
SDK=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk; [ -d "$SDK" ] || SDK=$(xcrun --show-sdk-path)
T=$(mktemp -d)
for a in arm64 x86_64; do swiftc -sdk "$SDK" -target $a-apple-macos14.0 -O -swift-version 5 "$R/app/main.swift" -o "$T/$a" & done; wait
lipo -create "$T/arm64" "$T/x86_64" -output "$A/Contents/MacOS/Kusanagi"; rm -r "$T"
cat > "$A/Contents/Info.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>com.masjaya.kusanagi</string><key>CFBundleName</key><string>Kusanagi</string>
<key>CFBundleExecutable</key><string>Kusanagi</string><key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.3.0</string><key>LSMinimumSystemVersion</key><string>14.0</string><key>LSUIElement</key><true/>
<key>NSAppTransportSecurity</key><dict><key>NSAllowsLocalNetworking</key><true/></dict>
</dict></plist>
P
codesign --force -s - "$A"; echo built
