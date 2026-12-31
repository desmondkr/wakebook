#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Puts an already built app binary into an app bundle: build-app.sh BINARY OUTPUT_FOLDER
set -euo pipefail
cd "$(dirname "$0")/.."
bin="$1"; app="$2/Wakebook.app"
icons="$(mktemp -d)"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
# The Swift build marks the app as made for macOS 14, which gives it the old look. Name the SDK it was really built with.
vtool -set-build-version macos 14.0 "$(xcrun --show-sdk-version)" -replace -output "$app/Contents/MacOS/WakebookApp" "$bin" 2>/dev/null
chmod +x "$app/Contents/MacOS/WakebookApp"
cp app/Info.plist "$app/Contents/"
cp LICENSE "$app/Contents/Resources/"
swift app/make-icon.swift "$icons/AppIcon.iconset"
iconutil -c icns "$icons/AppIcon.iconset" -o "$app/Contents/Resources/AppIcon.icns"
rm -rf "$icons"
codesign --force --sign - "$app"
