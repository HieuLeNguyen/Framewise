#!/bin/bash
# Chặn bản build vi phạm ràng buộc bảo mật trong spec (mục 2). Trả mã lỗi khác 0 khi vi phạm.
set -euo pipefail
APP="${1:?Cách dùng: verify-security.sh <đường dẫn .app>}"
BIN="$APP/Contents/MacOS/Framewise"
fail() { echo "✘ $1" >&2; exit 1; }

codesign --verify --strict "$APP" || fail "Chữ ký không hợp lệ"

ENT=$(codesign -d --entitlements - --xml "$APP" 2>/dev/null | plutil -convert json -o - - 2>/dev/null || echo '{}')
ALLOWED='["com.apple.security.app-sandbox", "com.apple.security.assets.pictures.read-write", "com.apple.security.files.bookmarks.app-scope", "com.apple.security.files.user-selected.read-write"]'
ACTUAL=$(echo "$ENT" | /usr/bin/python3 -I -c 'import json,sys; print(json.dumps(sorted(json.load(sys.stdin).keys())))')
[[ "$ACTUAL" == "$ALLOWED" ]] || fail "Entitlements khác danh sách cho phép: $ACTUAL"
grep -q '"com.apple.security.app-sandbox":true' <<<"$ENT" || fail "App Sandbox không bật"

# Lưu ra biến trước khi grep: grep -q thoát sớm làm codesign nhận SIGPIPE, pipefail báo lỗi giả.
SIGINFO=$(codesign -d --verbose "$APP" 2>&1)
grep -q 'flags=.*runtime' <<<"$SIGINFO" || fail "Hardened Runtime không bật"

# Chỉ lấy dòng thụt lề (thư viện); bản universal có thêm dòng tiêu đề cho từng kiến trúc.
BAD=$(otool -L "$BIN" | awk '/^[ \t]/{print $1}' | sort -u \
  | grep -vE '^(/System/Library/|/usr/lib/|@rpath/ChupCore\.framework/)' || true)
[[ -z "$BAD" ]] || fail "Liên kết tới thư viện ngoài hệ thống: $BAD"

# Không được có mã mạng trong binary (app và framework lõi)
for b in "$BIN" "$APP/Contents/Frameworks/ChupCore.framework/ChupCore"; do
  SYMS=$(nm -u "$b" 2>/dev/null || true)
  grep -qiE 'URLSession|nw_connection|NWConnection' <<<"$SYMS" && fail "Phát hiện API mạng trong $(basename "$b")"
done

echo "✔ verify-security: đạt"
