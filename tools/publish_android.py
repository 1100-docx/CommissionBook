#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""发版打包：把 APK 复制进 dist/，并重建仓库根目录的 version.json（App 检查更新就读它）。"""
import hashlib, json, pathlib, shutil, sys

# ⚠️ 2026-12-08 修：工程从 ~/Developer 挪进 iCloud 之后，原来写死的 home 路径就找不到了
#    （报错 FileNotFoundError: .../Developer/AndroidLearning/CommissionBook/dist）。
#    改成「按这个脚本自己的位置往上找工程根」—— 挪到哪都不会再断。
repo = pathlib.Path(__file__).resolve().parent.parent
apk = repo / "app/build/outputs/apk/release/app-release.apk"
dist = repo / "dist"
dist.mkdir(exist_ok=True)

version_name = sys.argv[1] if len(sys.argv) > 1 else "3.5.7"
version_code = int(sys.argv[2]) if len(sys.argv) > 2 else 31

# 更新说明（App 的「检查更新」弹框里那一块「更新内容」显示的就是它）。
#
# ⚠️ 2026-10-06 改：**这段字以后归逸风自己写**。
#    他原话「我还在想Android版本要不要显示更新的时候显示我写的更新说明」——
#    要，而且本来就显示。所以做法是：说明写在 tools/更新说明.txt 里，
#    这个脚本自动读进来。想改措辞就改那个 txt，不用重新编译（version.json
#    是运行时联网取的，改完推上去，别人下次检查更新就看到新的了）。
#
#    优先级：命令行第 3 个参数 > tools/更新说明.txt > 留空。
#    留空的话 App 那边会显示「（这一版没写更新说明）」。
notes_file = repo / "tools/更新说明.txt"
# ⚠️ 2026-12-15 修：以前只判 `len(sys.argv) > 3` —— 传一个**空字符串**当第 3 个参数
#    （想用第 4 个参数设 mandatory 时很自然会这么写：`... 3.9.68 156 "" true`）
#    会把文件里写好的说明覆盖成空，App 里就显示「（这一版没写更新说明）」。现在空串也落回文件。
if len(sys.argv) > 3 and sys.argv[3].strip():
    notes = sys.argv[3]
elif notes_file.is_file():
    notes = notes_file.read_text(encoding="utf-8").strip()
else:
    notes = ""

h = hashlib.sha256()
with apk.open("rb") as f:
    for chunk in iter(lambda: f.read(1 << 20), b""):
        h.update(chunk)
digest = h.hexdigest()
size = apk.stat().st_size

name = f"CommissionBook_{version_name}.apk"
shutil.copy2(apk, dist / name)

# 只留最新那份，别让仓库一直堆二进制
for old in dist.glob("CommissionBook_*.apk"):
    if old.name != name:
        old.unlink()

# 强制更新 / 可选更新（2026-12-09 加）。
#
# ⚠️ 逸风定的规矩（对照千问小讲堂那张「版本比对逻辑」）：
#   · 这一版**只是加了新功能**  → 可选更新 → 第 4 个参数不写（= false）→ 弹窗里有「跳过这个版本」
#   · 这一版**含 Bug 修复**      → 强制更新 → 第 4 个参数写 true / 1 / yes
#                                 → App 里没有跳过按钮，点旁边也关不掉；没装完下次启动接着说
#
# 用法：python3 tools/publish_android.py 3.9.53 141 "" true
mandatory = len(sys.argv) > 4 and sys.argv[4].strip().lower() in ("true", "1", "yes", "y", "mandatory")

manifest = {
    "versionCode": version_code,
    "versionName": version_name,
    "url": f"https://raw.githubusercontent.com/1100-docx/CommissionBook/main/dist/{name}",
    "size": size,
    "sha256": digest,
    "notes": notes,
    "mandatory": mandatory,
}
(repo / "version.json").write_text(
    json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
)

print(f"size   = {size:,} bytes ({size / 1024 / 1024:.2f} MB)")
print(f"sha256 = {digest}")
print()
print((repo / "version.json").read_text(encoding="utf-8"))
print("dist/ :", sorted(p.name for p in dist.iterdir()))
