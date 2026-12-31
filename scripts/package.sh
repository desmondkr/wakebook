#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Builds dist/Wakebook-VERSION.pkg for Apple silicon and Intel. Installs nothing.
set -euo pipefail
cd "$(dirname "$0")/.."
version="$(plutil -extract CFBundleShortVersionString raw app/Info.plist)"
id=io.github.desmondkr.wakebook
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

builds=()
for arch in arm64 x86_64; do
    swift build -c release --triple "$arch-apple-macosx14.0" --scratch-path ".build/$arch" & builds+=($!)
done
for build in "${builds[@]}"; do wait "$build"; done
for name in wakebook WakebookApp; do
    lipo -create .build/arm64/release/$name .build/x86_64/release/$name -output "$work/$name"
done
codesign --force --sign - "$work/wakebook"

# The app is the payload. The service comes with the installer script, which runs the same install.sh as a source build.
mkdir -p "$work/root/Applications" "$work/scripts/wakebook/scripts" "$work/scripts/wakebook/.build/release" dist
./scripts/build-app.sh "$work/WakebookApp" "$work/root/Applications"
cp "$work/wakebook" "$work/scripts/wakebook/.build/release/"
cp scripts/install.sh scripts/uninstall.sh scripts/config.default.json scripts/$id.daemon.plist "$work/scripts/wakebook/scripts/"
install -m 755 scripts/pkg-preinstall.sh "$work/scripts/preinstall"
install -m 755 scripts/pkg-postinstall.sh "$work/scripts/postinstall"

# Otherwise the installer would update a copy of the app elsewhere instead of the one in /Applications.
pkgbuild --analyze --root "$work/root" "$work/parts.plist" >/dev/null
plutil -replace 0.BundleIsRelocatable -bool false "$work/parts.plist"
pkgbuild --root "$work/root" --component-plist "$work/parts.plist" --scripts "$work/scripts" \
    --identifier "$id.pkg" --version "$version" --install-location / "$work/wakebook.pkg" >/dev/null

cat > "$work/distribution.xml" <<XML
<?xml version="1.0" encoding="utf-8"?>
<installer-gui-script minSpecVersion="2">
    <title>Wakebook $version</title>
    <options customize="never" require-scripts="false" hostArchitectures="arm64,x86_64"/>
    <domains enable_localSystem="true"/>
    <volume-check><allowed-os-versions><os-version min="14.0"/></allowed-os-versions></volume-check>
    <choices-outline><line choice="all"/></choices-outline>
    <choice id="all" title="Wakebook"><pkg-ref id="$id.pkg"/></choice>
    <pkg-ref id="$id.pkg" version="$version">wakebook.pkg</pkg-ref>
</installer-gui-script>
XML
productbuild --distribution "$work/distribution.xml" --package-path "$work" "dist/Wakebook-$version.pkg" >/dev/null
echo "dist/Wakebook-$version.pkg"
