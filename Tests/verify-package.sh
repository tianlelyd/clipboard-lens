#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Info.plist)
name="Clipboard-Lens-$version-macOS-universal.zip"
temp=$(mktemp -d /private/tmp/clipboard-lens-verify.XXXXXX)
trap 'rm -rf -- "$temp"' EXIT
(cd dist && shasum -a 256 -c "$name.sha256")
ditto -x -k "dist/$name" "$temp"
app="$temp/Clipboard Lens.app"
exe="$app/Contents/MacOS/ClipboardLens"
test -x "$exe"
for arch in arm64 x86_64; do lipo "$exe" -verify_arch "$arch"; done
codesign --verify --strict --all-architectures "$app"
cmp Info.plist "$app/Contents/Info.plist"
cmp LICENSE "$app/Contents/Resources/LICENSE.txt"
test -s "$app/Contents/Resources/ClipboardLens.icns"
test "$(find "$temp" -type f | wc -l | tr -d ' ')" = 5
test -z "$(find "$temp" -type l -print)"
grep -qF '(LICENSE)' README.md
grep -qF '(LICENSE)' README.zh-CN.md
echo "PASS  $version / $(lipo "$exe" -archs) / signatures / MIT text / clean archive"
