#!/bin/bash
# 命令行构建约稿账本（真机 Debug 包，带自动签名）
#
# 为什么要这个脚本：Xcode 界面有时会对「磁盘上被改过的 project.pbxproj」
# 认旧的状态（我这边改完工程文件，那边还拿着旧的内存副本），于是一直红。
# 这条命令跟 Xcode 点 Run 用的是同一套流程，能过就说明工程本身没问题。
#
# 用法：bash build.sh
# 产物：~/Library/Developer/Xcode/DerivedData/CommissionBook-*/Build/Products/Debug-iphoneos/CommissionBook.app

set -euo pipefail
cd "$(dirname "$0")"

echo "==> 构建（真机 Debug，自动签名）"
xcodebuild \
  -project CommissionBook.xcodeproj \
  -scheme CommissionBook \
  -sdk iphoneos \
  -configuration Debug \
  -destination 'generic/platform=iOS' \
  -allowProvisioningUpdates \
  OTHER_SWIFT_FLAGS='$(inherited) -disable-sandbox' \
  build 2>&1 | grep -E "error:|warning: .*(unused|never)|Signing Identity|Provisioning Profile|BUILD (SUCCEEDED|FAILED)" || true

echo
echo "==> 产物位置"
find ~/Library/Developer/Xcode/DerivedData -maxdepth 5 -name "CommissionBook.app" -path "*Debug-iphoneos*" 2>/dev/null | head -3
