#!/usr/bin/env python3
"""
扫 strings.xml 里的「裸 %」（2026-12-08 加，被一次线上闪退换来的）。

⚠️ 为什么必须有这一道：
   `AppCtx.s(id, vararg args)` 是**始终**走 `context.getString(id, *args)` 的，
   也就是**每一次取字符串都会过 `String.format`**。
   所以只要某条文案里有一个没转义的裸 `%`（比如「推荐不透明度 20–40%」这种），
   一取就抛：
       java.util.UnknownFormatConversionException: Conversion = '/'
   （2026-12-08 3.9.46 真机闪退就是这么来的：那条文案是「…20–40% / 50–70%」，
     `%` 后面跟了个 `/`，格式化器直接把 `/` 当成了转换符。）

   合法写法只有两种：`%%`（想显示一个 %）、`%1$s` / `%2$d`（带参数占位）。
   界面里那种「拼接」出来的百分比（Kotlin 里的 "$n%"）不受影响，这里只扫资源 XML。

用法：python3 tools/check_strings_percent.py     # 有裸 % → 退出码 1
"""
import io
import os
import re
import sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "app", "src", "main", "res")
LEGAL = re.compile(r"%%|%\d+\$[sdf]")

def main() -> int:
    bad = []
    for d in sorted(os.listdir(ROOT)):
        p = os.path.join(ROOT, d, "strings.xml")
        if not d.startswith("values") or not os.path.isfile(p):
            continue
        s = io.open(p, encoding="utf-8").read()
        for m in re.finditer(r'<string name="([^"]+)">(.*?)</string>', s, re.S):
            name, body = m.group(1), m.group(2)
            if "%" in LEGAL.sub("", body):
                bad.append((d, name, body.strip()[:70]))
    if bad:
        print("❌ 有裸 % —— AppCtx.s 每次取串都会过 String.format，一取就崩：")
        for d, name, body in bad:
            print(f"   {d:14} {name:26} {body}")
        print("   改法：想显示一个 % 就写 %%；带参数占位写 %1$s / %2$d")
        return 1
    print("   ✅ 没裸 %")
    return 0

if __name__ == "__main__":
    sys.exit(main())
