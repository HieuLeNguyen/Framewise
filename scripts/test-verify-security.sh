#!/bin/bash
# Kiểm thử âm tính: ký lại bản build với quyền mạng, verify-security.sh PHẢI thất bại.
set -euo pipefail
cd "$(dirname "$0")/.."
SIGN_ID="${CHUP_SIGN_ID:-C2354FBAB54FF2208C45C28779D30A83CC898902}"
[[ -d "build/Framewise.app" ]] || { echo "Chưa có build/Framewise.app – chạy ./scripts/build-app.sh trước"; exit 1; }

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
cp -R "build/Framewise.app" "$TMP/Framewise.app"
cp Chup/Chup.entitlements "$TMP/bad.entitlements"
# Khoá có dấu chấm nên dùng PlistBuddy (plutil hiểu dấu chấm là đường dẫn lồng nhau)
/usr/libexec/PlistBuddy -c "Add :com.apple.security.network.client bool true" "$TMP/bad.entitlements"
codesign --force --options runtime --timestamp=none --sign "$SIGN_ID" \
  --entitlements "$TMP/bad.entitlements" "$TMP/Framewise.app" 2>/dev/null

if ./scripts/verify-security.sh "$TMP/Framewise.app" 2>"$TMP/err"; then
  echo "✘ verify-security KHÔNG chặn được bản build có quyền mạng"; exit 1
fi
echo "✔ verify-security đã chặn quyền mạng: $(cat "$TMP/err")"
