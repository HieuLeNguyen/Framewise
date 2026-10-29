#!/bin/bash
# Chạy kiểm thử đơn vị của ChupCore, chỉ in phần tóm tắt và lỗi.
set -uo pipefail
cd "$(dirname "$0")/.."
xcodegen generate --quiet
xcodebuild test -project Chup.xcodeproj -scheme Chup -destination 'platform=macOS,arch=arm64' \
  CODE_SIGNING_ALLOWED=NO 2>&1 | grep -E "error:|: error|failed \(|Executed [0-9]+ test|\*\* TEST" | sort -u
exit "${PIPESTATUS[0]}"
