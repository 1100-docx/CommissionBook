#!/bin/bash
# 打 Release IPA（build40 起用）：archive → exportArchive → 改名放到桌面
set -euo pipefail
cd "$(dirname "$0")/.."

BUILD="${1:?用法: bash tools/build_ipa.sh <build号>}"
ARCHIVE="/tmp/cb_build${BUILD}.xcarchive"
OUT="/tmp/cb_export_${BUILD}"

rm -rf "$ARCHIVE" "$OUT"

echo "==> archive (build $BUILD)"
xcodebuild \
  -project CommissionBook.xcodeproj \
  -scheme CommissionBook \
  -configuration Release \
  -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  -archivePath "$ARCHIVE" \
  -allowProvisioningUpdates \
  OTHER_SWIFT_FLAGS='$(inherited) -disable-sandbox' \
  archive 2>&1 | grep -E "error:|warning: .*(unused|never)|Signing Identity|Provisioning Profile|ARCHIVE (SUCCEEDED|FAILED)|BUILD (SUCCEEDED|FAILED)" || true

echo "==> export"
xcodebuild -exportArchive \
  -archivePath "$ARCHIVE" \
  -exportOptionsPlist tools/ExportOptions.plist \
  -exportPath "$OUT" 2>&1 | grep -E "error:|EXPORT (SUCCEEDED|FAILED)|Exported" || true

IPA=$(ls "$OUT"/*.ipa 2>/dev/null | head -1)
if [ -z "$IPA" ]; then echo "❌ 没导出 ipa"; exit 1; fi
DEST="$HOME/Desktop/CommissionBook_4.0.0_build${BUILD}.ipa"
cp "$IPA" "$DEST"
ls -l "$DEST"
shasum -a 256 "$DEST"
