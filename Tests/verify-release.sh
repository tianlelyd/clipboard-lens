#!/bin/bash
# Verify the signed GitHub asset separately from the ad hoc development ZIP.
set -euo pipefail
zip=${1:?Usage: ./Tests/verify-release.sh /path/to/Clipboard-Lens.zip}
[[ "$zip" = /* ]] || zip="$PWD/$zip"
cd "$(dirname "$0")/.."
work=$(mktemp -d /private/tmp/clipboard-lens-release-check.XXXXXX)
trap 'rm -rf -- "$work"' EXIT
app="$work/Clipboard Lens.app"
exe="$app/Contents/MacOS/ClipboardLens"

unzip -Z1 "$zip" | LC_ALL=C sort > "$work/files"
diff -u <(LC_ALL=C sort <<'FILES'
Clipboard Lens.app/
Clipboard Lens.app/Contents/
Clipboard Lens.app/Contents/CodeResources
Clipboard Lens.app/Contents/Info.plist
Clipboard Lens.app/Contents/MacOS/
Clipboard Lens.app/Contents/MacOS/ClipboardLens
Clipboard Lens.app/Contents/Resources/
Clipboard Lens.app/Contents/Resources/ClipboardLens.icns
Clipboard Lens.app/Contents/Resources/LICENSE.txt
Clipboard Lens.app/Contents/_CodeSignature/
Clipboard Lens.app/Contents/_CodeSignature/CodeResources
FILES
) "$work/files"
ditto -x -k "$zip" "$work"
test -z "$(find "$app" -type l -print)"
test -x "$exe"
cmp Info.plist "$app/Contents/Info.plist"
cmp LICENSE "$app/Contents/Resources/LICENSE.txt"
codesign --verify --strict --deep --all-architectures "$app"
for arch in arm64 x86_64; do
  lipo "$exe" -verify_arch "$arch"
  signature=$(codesign --display --verbose=2 --arch "$arch" "$app" 2>&1)
  grep -q '^Authority=Developer ID Application:' <<< "$signature"
  grep -q '^Timestamp=' <<< "$signature"
  grep -q '(runtime)' <<< "$signature"
  if [[ -n "${EXPECTED_TEAM_ID:-}" ]]; then
    grep -qxF "TeamIdentifier=$EXPECTED_TEAM_ID" <<< "$signature"
  fi
done
xcrun stapler validate "$app"
spctl --assess --type execute --verbose=2 "$app"
syspolicy_check distribution "$app"
shasum -a 256 "$zip"
