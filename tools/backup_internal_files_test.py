#!/usr/bin/env python3
"""名字闸漂移检查：App 写盘的每个 .json，是否都进了 Backup.swift 的排除表。

起因（2026-12-03）：头像功能加了 `avatars.json`，可 `Backup.candidates()` 里
那张手写的排除表没跟上，于是「画师名 → base64」的字典被当成备份列在恢复页里。
这个脚本就是那道闸：**新加写盘文件忘了登记，它就会红。**

跑法：python3 tools/backup_internal_files_test.py
"""
import glob
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BACKUP = os.path.join(ROOT, "Backup.swift")

# 这些名字落在「约稿账本备份/」子文件夹里，本来就不进候选单，不需要登记
INSIDE_BACKUP_DIR = {"最新快照.json"}


def read(path):
    with open(path, encoding="utf-8") as fh:
        return fh.read()


def strip_line_comments(src):
    """去掉 `//` 行注释（字符串里的 `//` 极少见，这里只做「够用」的处理）。

    ⚠️ 2026-12-06 加：`parse_exclusions` 原来直接对着源码做非贪婪 `\\[(.*?)\\]`，
       结果 8 行数组里只要有一句注释写了 `[文件名]` 这种方括号，
       捕获就会**提前停在注释那个 `]` 上** —— 后面真正登记的名字全被漏掉，
       于是这个闸对「新加的文件」发出了假的 ❌（我这边就把 artistPhotos.json
       判成没登记，其实早就写进去了）。先剥注释再解析，才不会被文案绊倒。
    """
    out = []
    for line in src.splitlines():
        i = line.find("//")
        out.append(line if i < 0 else line[:i])
    return "\n".join(out)


def parse_exclusions(src):
    """从 Backup.swift 里抠出 internalNames 集合和 internalPrefixes 数组。"""
    src = strip_line_comments(src)
    names = set()
    m = re.search(r"let internalNames:\s*Set<String>\s*=\s*\[(.*?)\]", src, re.S)
    if m:
        names = set(re.findall(r'"([^"]+)"', m.group(1)))
    prefixes = []
    m = re.search(r"let internalPrefixes\s*=\s*\[(.*?)\]", src, re.S)
    if m:
        prefixes = re.findall(r'"([^"]+)"', m.group(1))
    return names, prefixes


def write_targets():
    """扫所有 .swift 里写盘的 json 文件名（跳过带插值的模板名）。"""
    found = {}
    pat = re.compile(r'appendingPathComponent\("([^"\\]+\.json)"\)')
    for path in glob.glob(os.path.join(ROOT, "**", "*.swift"), recursive=True):
        rel = os.path.relpath(path, ROOT)
        if rel.startswith(("tools/", "build/")):
            continue
        for name in pat.findall(read(path)):
            found.setdefault(name, set()).add(rel)
    return found


def main():
    names, prefixes = parse_exclusions(read(BACKUP))
    print(f"排除表：{len(names)} 个固定名 {sorted(names)}")
    print(f"        前缀 {prefixes}\n")

    def covered(name):
        return name in names or any(name.startswith(p) for p in prefixes)

    targets = write_targets()
    print(f"扫到 {len(targets)} 个写盘的 json：\n")

    bad = []
    for name in sorted(targets):
        where = ", ".join(sorted(targets[name]))
        if name in INSIDE_BACKUP_DIR:
            print(f"  ⏭  {name:44} 在备份夹里，不需要登记（{where}）")
        elif covered(name):
            print(f"  ✅ {name:44} 已登记（{where}）")
        else:
            print(f"  ❌ {name:44} **没登记** —— 会被当成备份列在恢复页里（{where}）")
            bad.append((name, where))

    print("")
    if bad:
        print(f"{len(bad)} 个写盘文件没进排除表 ❌")
        print("去 Backup.swift 的 internalNames（或 internalPrefixes）补上，再跑一次。")
        print("补完记得跑回归测试：")
        print("  swiftc -o /tmp/backup_scan_test Backup.swift \\")
        print("         tools/backup_scan_test/stubs.swift tools/backup_scan_test/main.swift")
        return 1

    print("全部登记齐了 ✅")
    return 0


if __name__ == "__main__":
    sys.exit(main())
