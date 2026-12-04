#!/usr/bin/env python3
"""列出代码里 String(localized:) 用到、但三份 .strings 里还没有的键。"""
import re, sys, glob

LINE = re.compile(r'^\s*"((?:[^"\\]|\\.)*)"\s*=\s*"')
USED = re.compile(r'String\(localized:\s*"((?:[^"\\]|\\.)*)"')


def keys_of(path):
    out = set()
    with open(path, encoding="utf-8") as fh:
        for line in fh:
            m = LINE.match(line)
            if m:
                out.add(m.group(1))
    return out


have = keys_of("zh-Hans.lproj/Localizable.strings")

used = {}
for path in glob.glob("*.swift"):
    with open(path, encoding="utf-8") as fh:
        for i, line in enumerate(fh, 1):
            for m in USED.finditer(line):
                used.setdefault(m.group(1), []).append(f"{path}:{i}")

missing = {k: v for k, v in used.items() if k not in have}
print(f"代码里用到 {len(used)} 条，语言包里有 {len(have)} 条")
if missing:
    print(f"\n缺 {len(missing)} 条：")
    for k, where in sorted(missing.items()):
        print(f"  {k!r}  ← {where[0]}")
else:
    print("\n没有缺的 ✅")

# 反向：语言包里有、代码里没用到的（只报数，不动手）
unused = have - set(used)
print(f"\n语言包里有、String(localized:) 里没直接出现的：{len(unused)} 条（字面量 Text/Button 用的都在这类，正常）")
sys.exit(1 if missing else 0)
