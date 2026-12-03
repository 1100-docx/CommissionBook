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
    # ---- 生物识别诊断（2026-12-03 加，装上 iPhone 13 发现走的是密码档）----
    "重新检测": {
        "zh-Hans": "重新检测",
        "zh-TW": "重新檢測",
        "en-US": "Re-check",
    },
    "面容 / 指纹还没录入 —— 去「设置 → 面容 ID 与密码」录一下，回来点下面的重新检测": {
        "zh-Hans": "面容 / 指纹还没录入 —— 去「设置 → 面容 ID 与密码」录一下，回来点下面的重新检测",
        "zh-TW": "面容 / 指紋還沒錄入 —— 去「設定 → Face ID 與密碼」錄一下，回來點下面的重新檢測",
        "en-US": "Face ID / Touch ID isn't set up yet — add it in Settings → Face ID & Passcode, then tap Re-check below",
    },
    "本 App 的生物识别权限被关了 —— 去「设置 → 面容 ID 与密码 → 其他 App」把「约稿账本」打开": {
        "zh-Hans": "本 App 的生物识别权限被关了 —— 去「设置 → 面容 ID 与密码 → 其他 App」把「约稿账本」打开",
        "zh-TW": "本 App 的生物辨識權限被關了 —— 去「設定 → Face ID 與密碼 → 其他 App」把「約稿賬本」打開",
        "en-US": "Biometrics is turned off for this app — open Settings → Face ID & Passcode → Other Apps and switch Commission Ledger on",
    },
    "生物识别被锁住了 —— 先用密码解锁一次手机，再回来重试": {
        "zh-Hans": "生物识别被锁住了 —— 先用密码解锁一次手机，再回来重试",
        "zh-TW": "生物辨識被鎖住了 —— 先用密碼解鎖一次手機，再回來重試",
        "en-US": "Biometrics is locked out — unlock the phone once with its passcode, then try again",
    },
    "这台手机没设锁屏密码，只能用别的方式保护": {
        "zh-Hans": "这台手机没设锁屏密码，只能用别的方式保护",
        "zh-TW": "這支手機沒設螢幕鎖定密碼，只能用別的方式保護",
        "en-US": "This phone has no passcode set, so another way of protecting is needed",
    },
    "现在只能走密码（错误码 %d）—— 去「设置 → 面容 ID 与密码」看看有没有开启": {
        "zh-Hans": "现在只能走密码（错误码 %d）—— 去「设置 → 面容 ID 与密码」看看有没有开启",
        "zh-TW": "現在只能走密碼（錯誤碼 %d）—— 去「設定 → Face ID 與密碼」看看有沒有開啟",
        "en-US": "Only the passcode is available right now (error %d) — check Settings → Face ID & Passcode",
    },
    "这台手机既没设生物识别，也没设锁屏密码，锁不上": {
        "zh-Hans": "这台手机既没设生物识别，也没设锁屏密码，锁不上",
        "zh-TW": "這支手機既沒設生物辨識，也沒設螢幕鎖定密碼，鎖不上",
        "en-US": "This phone has neither biometrics nor a passcode, so it can't be locked",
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
