#!/usr/bin/env python3
"""从原版 3.9.48 的 IPA 里挖出 zh-HK / en-GB 的真实译文，跟 zh-TW / en-US 逐个比对。

用途：重建版在拆工程时把这两种语言弄丢了（原版 5 种：en-GB / en-US / zh-Hans /
zh-HK / zh-TW，重建版只有 3 种）。这个脚本负责量出「差多少」，再由
`gen_extra_locales.py` 决定怎么写回去。

用法：
    python3 tools/compare_extra_locales.py <原版 IPA 路径>
"""
import plistlib
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path


def load_from_ipa(ipa: str) -> dict:
    out = {}
    with zipfile.ZipFile(ipa) as z:
        app_prefix = next(n for n in z.namelist() if n.endswith(".app/Info.plist")).rsplit("/", 1)[0]
        for lang in ("zh-HK", "zh-TW", "en-GB", "en-US"):
            name = f"{app_prefix}/{lang}.lproj/Localizable.strings"
            try:
                data = z.read(name)
            except KeyError:
                print(f"  ⚠️ 原版里没有 {lang}")
                continue
            with tempfile.NamedTemporaryFile(suffix=".strings", delete=False) as fh:
                fh.write(data)
                tmp = fh.name
            # 编译过的 .strings 是二进制 plist，plutil 转成 xml 再读
            subprocess.run(["plutil", "-convert", "xml1", tmp], check=True)
            with open(tmp, "rb") as fh:
                out[lang] = plistlib.load(fh)
            Path(tmp).unlink()
    return out


def main() -> int:
    if len(sys.argv) < 2:
        print(__doc__)
        return 2
    orig = load_from_ipa(sys.argv[1])
    for lang, d in sorted(orig.items()):
        print(f"原版 {lang}: {len(d)} 条")

    for src, twin, cur in (("zh-HK", "zh-TW", "zh-TW"), ("en-GB", "en-US", "en-US")):
        a, b = orig.get(src, {}), orig.get(twin, {})
        if not a or not b:
            continue
        diff = {k: a[k] for k in a if k in b and a[k] != b[k]}
        same = {k for k in a if k in b and a[k] == b[k]}
        print(f"\n{src} vs {twin}：{len(a)} 条里 {len(diff)} 条不一样、{len(same)} 条相同")
        for k in list(diff)[:6]:
            print(f"    {k[:26]!r}\n      {src}: {diff[k][:60]!r}\n      {twin}: {b[k][:60]!r}")

    # 我们现有的和原版的键集重叠情况
    for lang, ours in (("zh-HK", "zh-TW"), ("en-GB", "en-US")):
        cur = set()
        p = Path(f"{ours}.lproj/Localizable.strings")
        with open(p, encoding="utf-8") as fh:
            for line in fh:
                line = line.strip()
                if line.startswith('"') and '" = "' in line:
                    cur.add(line[1:].split('" = "')[0])
        o = set(orig.get(lang, {}))
        print(f"\n{ours}（我们）{len(cur)} 条 vs 原版 {lang} {len(o)} 条："
              f"重叠 {len(cur & o)}、我们有它没有 {len(cur - o)}、它有我们没有 {len(o - cur)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
