#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app="dist/Clipboard Lens.app"
work=$(mktemp -d /private/tmp/clipboard-lens-build.XXXXXX)
cleanup() {
  for item in "$work"/{MakeIcon,ClipboardLens,ClipboardLens.icns} "$work"/AppIcon.iconset/*.png; do
    if [[ -f "$item" ]]; then unlink "$item"; fi
  done
  rmdir "$work/AppIcon.iconset" "$work"
}
trap cleanup EXIT
mkdir -p "$work/AppIcon.iconset"
target="$(uname -m)-apple-macosx14.0"
swiftc -swift-version 5 -target "$target" -parse-as-library -O Sources/*.swift -o "$work/ClipboardLens"
swiftc -swift-version 5 -target "$target" -parse-as-library Sources/Mark.swift Assets/MakeIcon.swift -o "$work/MakeIcon"
"$work/MakeIcon" "$work/AppIcon.iconset"
iconutil -c icns "$work/AppIcon.iconset" -o "$work/ClipboardLens.icns"
plutil -lint Info.plist
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Info.plist "$app/Contents/Info.plist"
mv -f "$work/ClipboardLens" "$app/Contents/MacOS/"
mv -f "$work/ClipboardLens.icns" "$app/Contents/Resources/"
codesign --force --sign - --timestamp=none "$app"
codesign --verify --strict "$app"
echo "Built $PWD/$app"
