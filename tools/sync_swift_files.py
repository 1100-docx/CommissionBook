#!/usr/bin/env python3
"""
sync_swift_files.py — 让 project.pbxproj 里的 .swift 清单跟磁盘上真实存在的文件对齐。

为什么需要它：
  本工程用的是**显式文件引用**（不是 Xcode 16 的自动同步文件夹）。也就是说：
    · 新加的 .swift 不登记进 pbxproj → 根本不参与编译，而且报错只说「找不到类型 X」，
      完全看不出是「文件压根没进编译」；
    · 删掉的 .swift 留在 pbxproj 里 → 编译报 "Build input file cannot be found"。

  手工改四处 UUID 很容易漏。这个脚本一次把「多登记」和「少登记」都修平。

用法：
  python3 tools/sync_swift_files.py           # 对齐
  python3 tools/sync_swift_files.py --dry     # 只看会改什么

退出码：0 正常；1 有改动但校验失败。
"""
import os
import re
import shutil
import subprocess
import sys
import secrets

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PBX = os.path.join(ROOT, "CommissionBook.xcodeproj", "project.pbxproj")
DRY = "--dry" in sys.argv


def new_uuid() -> str:
    return secrets.token_hex(12).upper()


def registered_swift_names(text: str):
    """pbxproj 里已登记的 .swift 文件名集合"""
    return set(re.findall(r"/\* ([^*]+\.swift) \*/", text))


def main() -> int:
    if not os.path.exists(PBX):
        print(f"❌ 找不到 {PBX}")
        return 1

    text = open(PBX, encoding="utf-8").read()
    disk = {f for f in os.listdir(ROOT) if f.endswith(".swift")}
    reg = registered_swift_names(text)

    to_remove = sorted(reg - disk)
    to_add = sorted(disk - reg)

    print(f"磁盘 {len(disk)} 个 · 已登记 {len(reg)} 个")
    if to_remove:
        print(f"→ 要摘掉（文件已不在）: {', '.join(to_remove)}")
    if to_add:
        print(f"→ 要登记: {', '.join(to_add)}")
    if not to_remove and not to_add:
        print("✅ 已经对齐，不用动")
        return 0

    orig = text

    # ---------- 1. 摘掉已删除的文件 ----------
    for name in to_remove:
        # 取这个文件名对应的 fileRef / buildFile UUID
        m = re.search(r"([0-9A-F]{24}) /\* " + re.escape(name) + r" \*/ = \{isa = PBXFileReference;", text)
        ref = m.group(1) if m else None
        m2 = re.search(r"([0-9A-F]{24}) /\* " + re.escape(name) + r" in Sources \*/", text)
        bf = m2.group(1) if m2 else None
        if not ref and not bf:
            print(f"  ⚠️ {name}: 在 pbxproj 里找不到可摘的条目，跳过")
            continue

        if bf:
            text = re.sub(r"[ \t]*" + bf + r" /\* " + re.escape(name) + r" in Sources \*/ = \{isa = PBXBuildFile;[^}]*\};\n", "", text)
        if ref:
            text = re.sub(r"[ \t]*" + ref + r" /\* " + re.escape(name) + r" \*/ = \{isa = PBXFileReference;[^}]*\};\n", "", text)
            text = re.sub(r"[ \t]*" + ref + r" /\* " + re.escape(name) + r" \*/,\n", "", text)
        if bf:
            text = re.sub(r"[ \t]*" + bf + r" /\* " + re.escape(name) + r" in Sources \*/,\n", "", text)

    # ---------- 2. 登记新文件 ----------
    if to_add:
        # 主组：**找 children 里含 Support.swift 的那个 PBXGroup**
        # （这个工程的主组名字正好叫 "Sources"，不叫 "CommissionBook"，按名字找会扑空）
        group_uuid = None
        for gm in re.finditer(r"([0-9A-F]{24}) /\* [^*]+ \*/ = \{\s*isa = PBXGroup;\s*children = \((.*?)\);", text, re.S):
            if "Support.swift" in gm.group(2):
                group_uuid = gm.group(1)
                break

        # Sources 构建阶段
        m = re.search(r"([0-9A-F]{24}) /\* Sources \*/ = \{\s*isa = PBXSourcesBuildPhase;", text)
        sources_uuid = m.group(1) if m else None

        if not group_uuid or not sources_uuid:
            print(f"❌ 找不到主组({group_uuid}) 或 Sources 阶段({sources_uuid})，放弃")
            return 1

        added_refs, added_bfs = [], []
        for name in to_add:
            ref, bf = new_uuid(), new_uuid()
            added_refs.append((ref, name))
            added_bfs.append((bf, ref, name))
            text = text.replace(
                f"\t\t{group_uuid} /* CommissionBook */ = {{\n\t\t\tisa = PBXGroup;\n\t\t\tchildren = (\n",
                f"\t\t{group_uuid} /* CommissionBook */ = {{\n\t\t\tisa = PBXGroup;\n\t\t\tchildren = (\n"
                f"\t\t\t\t{ref} /* {name} */,\n",
                1,
            )
            text = text.replace(
                f"\t\t{sources_uuid} /* Sources */ = {{\n\t\t\tisa = PBXSourcesBuildPhase;\n\t\t\tbuildActionMask = 2147483647;\n\t\t\tfiles = (\n",
                f"\t\t{sources_uuid} /* Sources */ = {{\n\t\t\tisa = PBXSourcesBuildPhase;\n\t\t\tbuildActionMask = 2147483647;\n\t\t\tfiles = (\n"
                f"\t\t\t\t{bf} /* {name} in Sources */,\n",
                1,
            )
            print(f"  ✅ {name}  fileRef={ref}  buildFile={bf}")

        # 追加 PBXBuildFile 段
        anchor = re.search(r"(/\* Begin PBXBuildFile section \*/\n)", text)
        if anchor:
            block = "".join(
                f"\t\t{bf} /* {name} in Sources */ = {{isa = PBXBuildFile; fileRef = {ref} /* {name} */; }};\n"
                for bf, ref, name in added_bfs
            )
            i = anchor.end()
            text = text[:i] + block + text[i:]

        # 追加 PBXFileReference 段
        anchor = re.search(r"(/\* Begin PBXFileReference section \*/\n)", text)
        if anchor:
            block = "".join(
                f"\t\t{ref} /* {name} */ = {{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; "
                f"path = {name}; sourceTree = \"<group>\"; }};\n"
                for ref, name in added_refs
            )
            i = anchor.end()
            text = text[:i] + block + text[i:]

    if text == orig:
        print("没有实际改动")
        return 0

    if DRY:
        print("（--dry，不写盘）")
        return 0

    shutil.copy2(PBX, "/tmp/project.pbxproj.bak")
    open(PBX, "w", encoding="utf-8").write(text)

    r = subprocess.run(["plutil", "-lint", PBX], capture_output=True, text=True)
    print(r.stdout.strip() or r.stderr.strip())
    if r.returncode != 0:
        shutil.copy2("/tmp/project.pbxproj.bak", PBX)
        print("❌ 校验失败，已回滚")
        return 1
    print("✅ 已写盘，校验通过")
    return 0


if __name__ == "__main__":
    sys.exit(main())
