#!/usr/bin/env python3
"""重建 zh-HK / en-GB 两套语言包（原版 5 种语言，重建版只剩 3 种）。

⚠️ 2026-12-04 逸风报的「重大 bug」：iOS 版实际只支持 3 种语言，不是 5 种。
   原版 3.9.48 的 IPA 里其实是 5 套：
       en-GB / en-US / zh-Hans / zh-HK / zh-TW
   重建工程时只搬了 en-US / zh-Hans / zh-TW，把 **en-GB 和 zh-HK 弄丢了**。
   （老源码树里也只有 3 套 —— 说明丢得比 2026-12 更早，不是这次改坏的。）

译文从哪儿来：
   · 原版 IPA 里那 650 条是**真译文**，zh-HK 甚至是粤语书面（「App 正常行就唔會有」），
     不是繁体直搬 —— 这份必须原样搬过来，不能拿 zh-TW 顶。
   · 3.9.48 之后新加的 278 条，原版里没有。这里**先用 zh-TW 的繁体顶上**，
     并在文件头注明「这些还没做港式本地化」。宁可留着待办，也别机器乱翻。
   · en-GB 跟 en-US 只差 3 条（colour / 日期写法），其余全同。

用法：
    python3 tools/gen_extra_locales.py <原版 IPA 路径>
    python3 tools/gen_extra_locales.py <IPA> --check    # 只看差多少，不写文件
"""
import plistlib
import re
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path

LANGS_IN_IPA = ("zh-HK", "zh-TW", "en-GB", "en-US")

PAIR = re.compile(r'^\s*"((?:[^"\\]|\\.)*)"\s*=\s*"((?:[^"\\]|\\.)*)"\s*;\s*$')

INFO_PLIST = {
    "zh-Hans": ("约稿账本", "约稿账本"),
    "zh-TW": ("約稿帳本", "約稿帳本"),
    "zh-HK": ("約稿帳本", "約稿帳本"),
    "en-US": ("Commission Book", "Commission Book"),
    "en-GB": ("Commission Book", "Commission Book"),
}


def load_from_ipa(ipa: str) -> dict:
    out = {}
    with zipfile.ZipFile(ipa) as z:
        app_prefix = next(n for n in z.namelist() if n.endswith(".app/Info.plist")).rsplit("/", 1)[0]
        for lang in LANGS_IN_IPA:
            name = f"{app_prefix}/{lang}.lproj/Localizable.strings"
            try:
                data = z.read(name)
            except KeyError:
                continue
            with tempfile.NamedTemporaryFile(suffix=".strings", delete=False) as fh:
                fh.write(data)
                tmp = fh.name
            subprocess.run(["plutil", "-convert", "xml1", tmp], check=True,
                           stdout=subprocess.DEVNULL)
            with open(tmp, "rb") as fh:
                out[lang] = plistlib.load(fh)
            Path(tmp).unlink()
    return out


def read_strings(path: str):
    """读成 [(key, value)] —— 保留原文（已经是转义过的形式），顺序也保留"""
    rows = []
    with open(path, encoding="utf-8") as fh:
        for line in fh:
            m = PAIR.match(line)
            if m:
                rows.append((m.group(1), m.group(2)))
    return rows


def esc(s: str) -> str:
    """把真值写成 .strings 里的转义形式"""
    return s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n")


def main() -> int:
    if len(sys.argv) < 2:
        print(__doc__)
        return 2
    check_only = "--check" in sys.argv
    orig = load_from_ipa(sys.argv[1])
    for lang in LANGS_IN_IPA:
        print(f"原版 {lang}: {len(orig.get(lang, {}))} 条")

    for src, fallback in (("zh-HK", "zh-TW"), ("en-GB", "en-US")):
        base = read_strings(f"{fallback}.lproj/Localizable.strings")
        o = orig.get(src, {})
        if not o:
            print(f"!! 原版里没有 {src}，跳过")
            continue

        out, from_orig, from_fallback = [], 0, 0
        for k, v in base:
            real_key = k.replace('\\"', '"').replace("\\\\", "\\")
            if real_key in o:
                out.append((k, esc(o[real_key])))
                from_orig += 1
            else:
                out.append((k, v))
                from_fallback += 1

        pending = len(base) - from_orig
        print(f"\n{src}: {from_orig} 条来自原版真译文，{from_fallback} 条先拿 {fallback} 顶")
        if check_only:
            continue

        header = (
            "/*\n"
            f" *  {src}.lproj/Localizable.strings\n"
            " *\n"
            f" *  这 {from_orig} 条是从原版 3.9.48 的 IPA 里原样搬出来的**真译文**\n"
            " *  （zh-HK 是粤语书面，不是繁体直搬 —— 别拿 zh-TW 覆盖掉）。\n"
            " *\n"
            f" *  ⚠️ 另外 {pending} 条是 3.9.48 之后新加的功能文案，原版里没有，\n"
            " *     现在是**拿 zh-TW / en-US 顶着的**，还没做当地化。要补就照原版\n"
            " *     那个语气重写，别机器直翻。\n"
            " *\n"
            " *  由 tools/gen_extra_locales.py 生成。别手改这个文件 ——\n"
            " *  下次跑脚本会被覆盖；要改就改脚本里的对照逻辑。\n"
            " */\n\n"
        )
        Path(f"{src}.lproj").mkdir(exist_ok=True)
        with open(f"{src}.lproj/Localizable.strings", "w", encoding="utf-8") as fh:
            fh.write(header)
            for k, v in out:
                fh.write(f'"{k}" = "{v}";\n')
        print(f"   → 写了 {src}.lproj/Localizable.strings（{len(out)} 条）")

    if check_only:
        return 0

    # InfoPlist.strings：App 名字按语言
    for lang, (display, name) in INFO_PLIST.items():
        d = Path(f"{lang}.lproj")
        if not d.exists():
            continue
        with open(d / "InfoPlist.strings", "w", encoding="utf-8") as fh:
            fh.write(f'"CFBundleDisplayName" = "{display}";\n')
            fh.write(f'"CFBundleName" = "{name}";\n')
    print("\nInfoPlist.strings 也补上了（5 种语言）")
    return 0


if __name__ == "__main__":
    sys.exit(main())
