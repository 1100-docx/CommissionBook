#!/usr/bin/env python3
"""把一个大的 Views.swift 按功能拆成多个文件（每个文件以功能命名）

边界按行号切，切之前**逐条断言**那一行确实是预期的 MARK 或 struct，
对不上就直接报错退出，绝不「大概是这里」地切。

用法： python3 tools/split_views.py
"""
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
HEADER = """//
//  {name}
//
//  从原版 Views*.swift 按功能拆出来的（2026-12-03 拆，逻辑一行没改）。
//

import SwiftUI
import Charts
import PhotosUI
import UniformTypeIdentifiers
"""

# (源文件, [(起始行, 目标文件名, 那一行应该是什么)])
PLAN = {
    "Views.swift": [
        (1,    "Ledger.swift",        "import SwiftUI"),
        (890,  "Editor.swift",        "// MARK: - 新增 / 编辑（同一个表单）"),
        (1188, "MainTabView.swift",   "// MARK: - 底部标签栏（TabView）"),
        (1441, "Stats.swift",         "// MARK: - 统计页（只算进行中的）"),
        (1760, "SaneTextField.swift", "// MARK: - 「像微信那样」的单行输入框（2026-10-17 加）"),
    ],
    "Views-Pages.swift": [
        (1,   "Artists.swift",   "import SwiftUI"),
        (84,  "Unpaid.swift",    "// MARK: - 未结清单"),
        (111, "NudgeSheet.swift","// MARK: - 催一催"),
        (137, "Share.swift",     "// MARK: - 分享预览"),
        (166, "Help.swift",      "// MARK: - 帮助 / 隐私政策 / 反馈"),
        (223, "Quotes.swift",    "// MARK: - 小工具页"),
        (241, "Phrases.swift",   "struct PhrasesView: View {"),
        (267, "CrashLog.swift",  "struct CrashLogView: View {"),
        (283, "QRTransfer.swift","// MARK: - 二维码传输（占位：用系统分享面板传备份文件）"),
        (346, "YearReport.swift","// MARK: - 年度报表"),
        (373, "ShareImage.swift","// MARK: - 分享图"),
        (395, "AppIcon.swift",   "// MARK: - 图标选择（占位：系统图标）"),
    ],
    "Views-Extra.swift": [
        (1,   "Avatar.swift",    "import SwiftUI"),
        (25,  "Photo.swift",     "// MARK: - 参考图横条"),
        (133, "Watermark.swift", "struct WatermarkOverlay: View {"),
        (167, "Popups.swift",    "// MARK: - 小弹层"),
        (246, "Nudge.swift",     "enum Nudge {"),
        (284, "Lock.swift",      "struct LockScreen: View {"),
    ],
}


def main() -> None:
    errors = []

    # 第一遍：先全部校验边界，一条不对就什么都不写
    for src, parts in PLAN.items():
        path = ROOT / src
        if not path.exists():
            errors.append(f"缺文件 {src}")
            continue
        lines = path.read_text().splitlines()
        for start, name, expect in parts:
            actual = lines[start - 1].strip() if start - 1 < len(lines) else "<越界>"
            if actual != expect.strip():
                errors.append(f"{src}:{start} 期望「{expect}」实际「{actual}」")
    if errors:
        print("边界校验失败，未做任何改动：")
        for e in errors:
            print("  -", e)
        sys.exit(1)

    # 第二遍：真的切
    written = []
    for src, parts in PLAN.items():
        path = ROOT / src
        lines = path.read_text().splitlines()
        for i, (start, name, _) in enumerate(parts):
            end = parts[i + 1][0] - 1 if i + 1 < len(parts) else len(lines)
            body = lines[start - 1:end]
            # 第一段把原来的 import 行去掉（统一换成 HEADER）
            while body and (body[0].startswith("import ") or body[0].strip() == ""):
                body.pop(0)
            text = HEADER.format(name=name) + "\n" + "\n".join(body).rstrip() + "\n"
            (ROOT / name).write_text(text)
            written.append((name, len(body)))

    # 第三遍：三份原文件删掉（内容已分散到各文件，git 里有原件可退）
    for src in PLAN:
        (ROOT / src).unlink()

    print("拆分完成：")
    for name, n in written:
        print(f"  {name:<22} {n} 行")


if __name__ == "__main__":
    main()
