#!/usr/bin/env python3
"""把这次新增的文案补进三份 Localizable.strings（只补缺的，已有的不动）。

用法：python3 tools/add_strings.py [--check]
  --check  只体检：报告三份语言包的键集是否一致、还缺哪些
"""
import re
import sys

LANGS = ["zh-Hans", "zh-TW", "en-US"]

# 新增文案：以简体原文为 key，三语对照
NEW = {
    "用 Touch ID 解锁": {
        "zh-Hans": "用 Touch ID 解锁",
        "zh-TW": "用 Touch ID 解鎖",
        "en-US": "Unlock with Touch ID",
    },
    "用 Touch ID 保护": {
        "zh-Hans": "用 Touch ID 保护",
        "zh-TW": "用 Touch ID 保護",
        "en-US": "Protect with Touch ID",
    },
    "用 Optic ID 解锁": {
        "zh-Hans": "用 Optic ID 解锁",
        "zh-TW": "用 Optic ID 解鎖",
        "en-US": "Unlock with Optic ID",
    },
    "用 Optic ID 保护": {
        "zh-Hans": "用 Optic ID 保护",
        "zh-TW": "用 Optic ID 保護",
        "en-US": "Protect with Optic ID",
    },
    "看一眼才能看": {
        "zh-Hans": "看一眼才能看",
        "zh-TW": "看一眼才能看",
        "en-US": "Glance to unlock",
    },
    "需要密码才能看": {
        "zh-Hans": "需要密码才能看",
        "zh-TW": "需要密碼才能看",
        "en-US": "Passcode required",
    },
    "用密码保护": {
        "zh-Hans": "用密码保护",
        "zh-TW": "用密碼保護",
        "en-US": "Protect with Passcode",
    },
    "验证后才能看": {
        "zh-Hans": "验证后才能看",
        "zh-TW": "驗證後才能看",
        "en-US": "Verify to view",
    },
    "设置 → 隐私 → %@": {
        "zh-Hans": "设置 → 隐私 → %@",
        "zh-TW": "設定 → 隱私 → %@",
        "en-US": "Settings → Privacy → %@",
    },
}

LINE = re.compile(r'^\s*"((?:[^"\\]|\\.)*)"\s*=\s*"')


def keys_of(path):
    out = set()
    with open(path, encoding="utf-8") as fh:
        for line in fh:
            m = LINE.match(line)
            if m:
                out.add(m.group(1))
    return out


def main() -> int:
    check_only = "--check" in sys.argv
    sets = {}
    for lang in LANGS:
        path = f"{lang}.lproj/Localizable.strings"
        sets[lang] = keys_of(path)
        print(f"{lang:<8} 现有 {len(sets[lang])} 条")

    common = set.intersection(*sets.values())
    for lang in LANGS:
        only = sets[lang] - common
        if only:
            print(f"⚠️  {lang} 独有 {len(only)} 条：{sorted(only)[:3]}")

    if check_only:
        return 0

    added_total = 0
    for lang in LANGS:
        path = f"{lang}.lproj/Localizable.strings"
        have = sets[lang]
        todo = [(k, v[lang]) for k, v in NEW.items() if k not in have]
        if not todo:
            print(f"{lang:<8} 不用补")
            continue
        with open(path, "a", encoding="utf-8") as fh:
            fh.write("\n/* 2026-12-03 加：面容 / 指纹 / 密码三档文案（iPhone Duo 是指纹机） */\n")
            for k, v in todo:
                fh.write(f'"{k}" = "{v}";\n')
        print(f"{lang:<8} 补了 {len(todo)} 条：{[k for k, _ in todo]}")
        added_total += len(todo)

    print(f"\n共补 {added_total} 条")
    # 补完再对一次
    after = {lang: keys_of(f"{lang}.lproj/Localizable.strings") for lang in LANGS}
    for lang in LANGS:
        print(f"{lang:<8} 现在 {len(after[lang])} 条")
    diff = set.union(*after.values()) - set.intersection(*after.values())
    print("三份键集", "一致 ✅" if not diff else f"不一致 ❌ 差 {sorted(diff)[:5]}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
