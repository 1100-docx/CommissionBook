#!/usr/bin/env python3
"""从本机 Xcode 的 CoreSimulator 设备档案里抓机型表，输出 Swift 字典（真数据，不手编）。

用法：python3 tools/scan_device_profiles.py            # 打印
     python3 tools/scan_device_profiles.py --swift     # 直接吐 Swift 片段
"""
import glob
import os
import plistlib
import sys

D = "/Library/Developer/CoreSimulator/Profiles/DeviceTypes"

rows = []
for p in sorted(glob.glob(D + "/*.simdevicetype/Contents/Resources/profile.plist")):
    # …/<机型名>.simdevicetype/Contents/Resources/profile.plist → 往上数三层才是名字
    dev_dir = os.path.dirname(os.path.dirname(os.path.dirname(p)))   # …/<机型名>.simdevicetype
    name = os.path.basename(dev_dir).replace(".simdevicetype", "")
    try:
        with open(p, "rb") as fh:
            d = plistlib.load(fh)
    except Exception:
        continue
    feats = d.get("supportedFeatures") or {}
    rows.append(
        {
            "name": name,
            "mid": d.get("modelIdentifier"),
            "family": d.get("supportedProductFamilyIDs") or [],
            "touchid": bool(feats.get("com.apple.touch-id")),
        }
    )

# 家族 1 = iPhone, 2 = iPad；同一 mid 可能有多条（不同档位共用机型号），去重留第一个
table = {}
touch = {}
for r in rows:
    if not r["mid"] or not (1 in r["family"] or 2 in r["family"]):
        continue
    if r["name"] in ("Contents", ""):      # 没解出名字的丢弃
        continue
    table.setdefault(r["mid"], r["name"])
    if r["touchid"]:
        touch[r["mid"]] = r["name"]

if "--swift" in sys.argv or "--inject" in sys.argv:
    lines = []
    lines.append("    /// 机型标识 → 机型名（由 `tools/scan_device_profiles.py` 从本机 SDK 生成，别手改）")
    lines.append("    static let names: [String: String] = [")
    for mid, name in sorted(table.items()):
        lines.append(f'        "{mid}": "{name}",')
    lines.append("    ]")
    lines.append("")
    lines.append("    /// 硬件上带指纹（本机 SDK 里带 `com.apple.touch-id` 标记的机型）")
    lines.append("    static let touchIDModels: Set<String> = [")
    for mid in sorted(touch):
        lines.append(f'        "{mid}",   // {touch[mid]}')
    lines.append("    ]")
    block = "\n".join(lines)

    if "--inject" in sys.argv:
        target = sys.argv[sys.argv.index("--inject") + 1]
        with open(target, encoding="utf-8") as fh:
            src = fh.read()
        if "// @@TABLE@@" not in src:
            raise SystemExit(f"{target} 里找不到 // @@TABLE@@ 标记，不注入")
        with open(target, "w", encoding="utf-8") as fh:
            fh.write(src.replace("// @@TABLE@@", block))
        print(f"已注入 {target}：机型 {len(table)} 条，指纹 {len(touch)} 条")
    else:
        print(block)
else:
    print(f"机型表 {len(table)} 条；其中带指纹 {len(touch)} 条\n")
    for mid, name in sorted(table.items()):
        print(f'{mid:<10} {name}{"   ← 指纹" if mid in touch else ""}')
