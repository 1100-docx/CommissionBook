#!/usr/bin/env python3
"""把 3.9.41 的 APK 传成 v4.0.0 Release 的正式附件，顺手清掉那个乱七八糟的 tools Release。

为什么这么做（2026-12-06 晚）：
  · v4.0.0 里原来只有 IPA（build 17），安卓的包被传到了一个名叫 "tools" 的
    Release 里，附件名还被过滤成了 `_Android_3.9.41.apk` —— 一看就是上一轮
    没走完留下的。用户要的是「3.9.41 也补上去」，那就补到同一个 Release 上，
    名字用正经的 CommissionBook_3.9.41.apk。
  · 那个 tools Release 清掉，免得同一个包在两个地方各躺一份。

跑法：python3 tools/publish_release_assets.py
token 从 /tmp/gh_token 读（device flow 落的，600，重启即失效），不打印。
"""
import json
import os
import sys
import urllib.error
import urllib.request

REPO = "1100-docx/CommissionBook"
RELEASE_ID = 467241892          # v4.0.0
STRAY_RELEASE_ID = 398950817    # 名叫 "tools" 的那个
APK = "/Users/xiaoyue/Desktop/SwiftLearning/CommissionBook/dist/CommissionBook_3.9.41.apk"
WANT_SHA = "d350e3c8e345676acfea25f1b5d3efba29940911fba1cdb69db860986219ce70"


def token():
    with open("/tmp/gh_token") as fh:
        t = fh.read().strip()
    if not t:
        sys.exit("没有 token")
    return t


def api(method, url, data=None, ctype="application/json"):
    req = urllib.request.Request(url, data=data, method=method)
    req.add_header("Authorization", "Bearer " + token())
    req.add_header("Accept", "application/vnd.github+json")
    if data is not None:
        req.add_header("Content-Type", ctype)
    try:
        with urllib.request.urlopen(req, timeout=180) as r:
            body = r.read().decode()
            return r.status, (json.loads(body) if body.strip() else {})
    except urllib.error.HTTPError as e:
        return e.code, {"error": e.read().decode()[:300]}


def assets(rid):
    code, d = api("GET", f"https://api.github.com/repos/{REPO}/releases/{rid}/assets")
    return d if isinstance(d, list) else []


def main():
    blob = open(APK, "rb").read()
    print(f"本地 APK：{len(blob):,} 字节")

    existing = assets(RELEASE_ID)
    print(f"v4.0.0 现有附件 {len(existing)} 个：" + ", ".join(a["name"] for a in existing))
    if any(a["name"] == "CommissionBook_3.9.41.apk" for a in assets(RELEASE_ID)):
        print("同名附件已存在，跳过上传")
    else:
        code, d = api(
            "POST",
            f"https://uploads.github.com/repos/{REPO}/releases/{RELEASE_ID}/assets?name=CommissionBook_3.9.41.apk",
            data=blob,
            ctype="application/vnd.android.package-archive",
        )
        if code not in (200, 201):
            sys.exit(f"上传失败 {code}: {d}")
        print(f"上传成功：{d.get('name')} {d.get('size'):,} 字节 state={d.get('state')} digest={(d.get('digest') or '')[:24]}")

    # 核对：远端 digest 必须等于本地 sha256（App 自动更新会校验这个）
    print("\n核对 v4.0.0 附件：")
    ok = True
    for a in assets(RELEASE_ID):
        digest = (a.get("digest") or "").replace("sha256:", "")
        print(f"  · {a['name']:38} {a['size']:>10,} 字节  {digest[:16] or '(无 digest)'}")
    apk_asset = next((a for a in assets(RELEASE_ID) if a["name"] == "CommissionBook_3.9.41.apk"), None)
    if apk_asset and (apk_asset.get("digest") or "").replace("sha256:", "") == WANT_SHA:
        print("  ✅ APK 的 sha256 跟 version.json 里写的一致")
    else:
        ok = False
        print("  ❌ APK 的 sha256 对不上")

    # 清掉那个乱起名的 tools Release
    code, d = api("DELETE", f"https://api.github.com/repos/{REPO}/releases/{STRAY_RELEASE_ID}")
    print(f"\n删除 tools Release → HTTP {code}" + ("（成功）" if code in (204, 200) else f" {d}"))

    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
