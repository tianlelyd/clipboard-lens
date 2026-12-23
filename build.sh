#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
if [[ $# -gt 1 || ( $# -eq 1 && "$1" != --universal ) ]]; then
  echo "Usage: ./build.sh [--universal]" >&2
  exit 2
fi

name="Clipboard Lens.app"
out="dist/$name"
host=$(uname -m)
minimum=$(/usr/libexec/PlistBuddy -c "Print :LSMinimumSystemVersion" Info.plist)
version=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Info.plist)
plutil -lint Info.plist
mkdir -p dist
work=$(mktemp -d "$PWD/dist/.build.XXXXXX")
cleanup() {
  if [[ -d "$work/previous.app" && ! -e "$out" ]]; then
    mv "$work/previous.app" "$out" || return
  fi
  rm -rf -- "$work"
}
trap cleanup EXIT
app="$work/$name"
exe="$app/Contents/MacOS/ClipboardLens"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$work/AppIcon.iconset"
cp Info.plist "$app/Contents/"
cp LICENSE "$app/Contents/Resources/LICENSE.txt"

compile() {
  swiftc -swift-version 5 -target "$1-apple-macosx$minimum" -parse-as-library -O Sources/*.swift -o "$2"
}
if [[ $# -eq 1 ]]; then
  compile arm64 "$work/arm64"
  compile x86_64 "$work/x86_64"
  lipo -create "$work/arm64" "$work/x86_64" -output "$exe"
  # Some lipo versions parse a second architecture as an extra input path.
  for arch in arm64 x86_64; do lipo "$exe" -verify_arch "$arch"; done
else
  compile "$host" "$exe"
fi
swiftc -swift-version 5 -target "$host-apple-macosx$minimum" -parse-as-library \
  Sources/Mark.swift Assets/MakeIcon.swift -o "$work/MakeIcon"
"$work/MakeIcon" "$work/AppIcon.iconset"
iconutil -c icns "$work/AppIcon.iconset" -o "$app/Contents/Resources/ClipboardLens.icns"
codesign --force --sign - --timestamp=none "$app"
codesign --verify --strict --all-architectures "$app"

# Archive the clean staging bundle. Never copy local logs or files from a previous build.
if [[ $# -eq 1 ]]; then
  package="Clipboard-Lens-$version-macOS-universal.zip"
  (cd "$work" && zip -qrX "$package" "$name" && shasum -a 256 "$package" > "$package.sha256")
fi
if [[ -e "$out" ]]; then
  id=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$out/Contents/Info.plist")
  if [[ -L "$out" || "$id" != io.github.tianlelyd.clipboard-lens ]]; then
    echo "Unexpected app at $out. Move it before building." >&2
    exit 1
  fi
  codesign --verify --strict --all-architectures "$out"
  mv "$out" "$work/previous.app"
fi
mv "$app" "$out"
echo "Built $PWD/$out"
if [[ $# -eq 1 ]]; then
  mv "$work/$package" "$work/$package.sha256" dist/
  echo "Packaged $PWD/dist/$package"
fi
