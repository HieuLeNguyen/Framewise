#!/bin/bash
# Build bản Debug có ký vào build/Debug-test để tự kiểm thử (cờ CHUP_SELFTEST chỉ có ở bản này).
set -euo pipefail
cd "$(dirname "$0")/.."
SIGN_ID="${CHUP_SIGN_ID:-4B76E513F464FD685727AC0A5DE168588E6EE8C2}"
D="build/Debug-test/Framewise.app"
xcodegen generate --quiet
xcodebuild -project Chup.xcodeproj -scheme Chup -configuration Debug -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=NO -quiet build
rm -rf build/Debug-test && mkdir -p build/Debug-test
cp -R build/DerivedData/Build/Products/Debug/Framewise.app "$D"
for f in "$D"/Contents/Frameworks/*; do codesign -f -o runtime --timestamp=none -s "$SIGN_ID" "$f"; done
codesign -f -o runtime --timestamp=none -s "$SIGN_ID" --entitlements Chup/Chup.entitlements "$D"
echo "✔ $D"
