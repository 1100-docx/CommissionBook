#!/usr/bin/env python3
"""把一个或多个 .swift 文件登记进 project.pbxproj（四处：PBXBuildFile / PBXFileReference /
主组 children / Sources 构建阶段）。

用法：
    python3 tools/add_swift_files.py Quote.swift QuoteViews.swift
    python3 tools/add_swift_files.py --list          # 看工程里已登记哪些

为什么需要它：本工程用的是**显式文件引用**（不是 Xcode 16 的自动同步组），
新文件不登记就根本不参与编译 —— 编译会报「找不到类型」，而且不告诉你是文件没加进去。

⚠️ 幂等：已经登记过的文件会跳过，重复跑安全。
⚠️ 改前自动备份 project.pbxproj 到 /tmp。
"""
import os
import re
import random
import shutil
import sys

PROJ = "CommissionBook.xcodeproj/project.pbxproj"


def new_id(existing):
    while True:
        h = "%024X" % random.getrandbits(96)
        if h not in existing:
            return h


def main():
    if not os.path.exists(PROJ):
        sys.exit(f"找不到 {PROJ} —— 请在工程根目录跑")

    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    orig = open(PROJ, encoding="utf-8").read()

    if "--list" in sys.argv:
        for m in re.finditer(r'path = "?([^";]+\.swift)"?; sourceTree', orig):
            print(m.group(1))
        return

    if not args:
        sys.exit(__doc__)

    text = orig
    added = []
    for name in args:
        if not os.path.exists(name):
            sys.exit(f"{name} 不存在")
        if f'/* {name} */' in text:
            print(f"· {name} 已登记，跳过")
            continue

        existing = set(re.findall(r"\b[0-9A-F]{24}\b", text))
        fid = new_id(existing)
        bid = new_id(existing | {fid})

        # ① PBXBuildFile
        anchor = "\n/* End PBXBuildFile section */"
        text = text.replace(
            anchor,
            f"\t\t{bid} /* {name} in Sources */ = {{isa = PBXBuildFile; fileRef = {fid} /* {name} */; }};\n"
            + anchor,
            1,
        )

        # ② PBXFileReference
        anchor = "\n/* End PBXFileReference section */"
        text = text.replace(
            anchor,
            f'\t\t{fid} /* {name} */ = {{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; '
            f'path = "{name}"; sourceTree = "<group>"; }};\n' + anchor,
            1,
        )

        # ③ 主组 children：挂在已有 Views.swift 后面（同一个组）
        m = re.search(r'(\t{4})([0-9A-F]{24}) /\* Views\.swift \*/,\n', text)
        if not m:
            sys.exit("找不到 Views.swift 的 children 行，工程结构变了？")
        text = text.replace(
            m.group(0),
            m.group(0) + f"{m.group(1)}{fid} /* {name} */,\n",
            1,
        )

        # ④ Sources 构建阶段：挂在 Views.swift in Sources 后面
        m = re.search(r'(\t{4})([0-9A-F]{24}) /\* Views\.swift in Sources \*/,\n', text)
        if not m:
            sys.exit("找不到 Views.swift in Sources 行")
        text = text.replace(
            m.group(0),
            m.group(0) + f"{m.group(1)}{bid} /* {name} in Sources */,\n",
            1,
        )

        added.append((name, fid, bid))

    if not added:
        print("没有需要新增的文件")
        return

    shutil.copy(PROJ, "/tmp/project.pbxproj.bak")
    open(PROJ, "w", encoding="utf-8").write(text)
    for name, fid, bid in added:
        print(f"✅ {name}  fileRef={fid}  buildFile={bid}")
    print(f"已备份原文件到 /tmp/project.pbxproj.bak")


if __name__ == "__main__":
    main()
