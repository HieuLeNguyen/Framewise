#!/bin/bash
# Build Release, ký bằng chứng chỉ Apple Development cố định, kiểm tra bảo mật.
set -euo pipefail
cd "$(dirname "$0")/.."

# Keychain có nhiều chứng chỉ trùng tên nên phải ký theo SHA-1.
# Đổi bằng biến môi trường khi chứng chỉ hết hạn (hết hạn 2027-10-19).
SIGN_ID="${CHUP_SIGN_ID:-C2354FBAB54FF2208C45C28779D30A83CC898902}"
APP_NAME="Framewise.app"

xcodegen generate --quiet
xcodebuild -project Chup.xcodeproj -scheme Chup -configuration Release \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=NO -quiet build

rm -rf "build/$APP_NAME"
cp -R build/DerivedData/Build/Products/Release/Framewise.app "build/$APP_NAME"

# Ký từ trong ra ngoài: framework trước, app sau (không dùng --deep).
codesign --force --options runtime --timestamp=none --sign "$SIGN_ID" \
  "build/$APP_NAME/Contents/Frameworks/ChupCore.framework"
codesign --force --options runtime --timestamp=none --sign "$SIGN_ID" \
  --entitlements Chup/Chup.entitlements "build/$APP_NAME"

./scripts/verify-security.sh "build/$APP_NAME"
echo "✔ Đã build: build/$APP_NAME"
