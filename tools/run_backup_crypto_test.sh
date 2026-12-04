#!/bin/bash
# 备份加密的双向回归：Swift 解安卓封的、安卓（Python 复刻）解 Swift 封的。
#
# 只跑这一个脚本就够。依赖 /tmp/cbvenv（cryptography），没有会自动建。
#
#   用法：tools/run_backup_crypto_test.sh
#
set -e
cd "$(dirname "$0")/.."

VENV=/tmp/cbvenv
if [ ! -x "$VENV/bin/python" ]; then
  echo "→ 建 venv 装 cryptography ..."
  python3 -m venv "$VENV"
  "$VENV/bin/pip" install --quiet --disable-pip-version-check cryptography
fi

echo "=== 1/4 Python 按安卓算法封两份 ==="
"$VENV/bin/python" tools/backup_crypto_vector.py make

echo ""
echo "=== 2/4 编译 Swift 侧（macOS，直接编 BackupCrypto.swift）==="
swiftc -O -o /tmp/cb_crypto_test BackupCrypto.swift tools/backup_crypto_test/main.swift

echo ""
echo "=== 3/4 Swift 解安卓封的 / 再封一份 ==="
/tmp/cb_crypto_test

echo ""
echo "=== 4/4 Python 解 Swift 封的 ==="
"$VENV/bin/python" tools/backup_crypto_vector.py check /tmp/cb_ios_envelope.json

echo ""
echo "双向互通 ✅"
