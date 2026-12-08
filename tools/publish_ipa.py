#!/usr/bin/env python3
"""把 build 18 的 IPA 传到 v4.0.0 Release，替换掉 build 17 那个附件。

为什么单独一个脚本：附件不能「就地更新」，只能先 DELETE 旧的再 POST 新的，
而且 GitHub 对同一个文件名会做过滤（中文/空格会被改成下划线），
所以名字里只用 ASCII，传完还要回读 digest 核对 —— 光看 200 说明不了字节对不对。

跑法：python3 tools/publish_ipa.py
token 从 /tmp/gh_token 读（device flow 落的，600，重启即失效），不打印。
"""
import hashlib
import json
import os
import sys
import urllib.request

REPO = "1100-docx/CommissionBook"
RELEASE_ID = 467241892                       # v4.0.0
OLD_ASSET_NAME = "CommissionBook_4.0.0_build17.ipa"
IPA = os.path.expanduser("~/Desktop/CommissionBook_4.0.0_build18.ipa")
NAME = "CommissionBook_4.0.0_build18.ipa"

TOKEN = open("/tmp/gh_token").read().strip()
if not TOKEN:
    sys.exit("没有 token")


def api(url, method="GET", data=None, ctype="application/json", accept="application/vnd.github+json"):
    req = urllib.request.Request(url, data=data, method=method)
    req.add_header("Authorization", "Bearer " + TOKEN)
    req.add_header("Accept", accept)
    req.add_header("X-GitHub-Api-Version", "2022-11-28")
    if data is not None:
        req.add_header("Content-Type", ctype)
    with urllib.request.urlopen(req, timeout=180) as r:
        body = r.read()
        return json.loads(body) if body else {}


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def main():
    local_sha = sha256(IPA)
    size = os.path.getsize(IPA)
    print(f"本地 {NAME}: {size} 字节  sha256={local_sha[:24]}…")

    assets = api(f"https://api.github.com/repos/{REPO}/releases/{RELEASE_ID}")
    for a in assets.get("assets", []):
        if a["name"] == OLD_ASSET_NAME:
            api(f"https://api.github.com/repos/{REPO}/releases/assets/{a['id']}", method="DELETE")
            print(f"已删旧附件 {OLD_ASSET_NAME} (id {a['id']})")

    with open(IPA, "rb") as f:
        blob = f.read()
    url = (f"https://uploads.github.com/repos/{REPO}/releases/{RELEASE_ID}/assets"
           f"?name={NAME}")
    out = api(url, method="POST", data=blob, ctype="application/octet-stream")
    print(f"已上传 id={out.get('id')} name={out.get('name')} size={out.get('size')}")

    # 回读核对：字节数 + digest 都要对上，不然等于白传
    check = api(f"https://api.github.com/repos/{REPO}/releases/{RELEASE_ID}")
    hit = [a for a in check.get("assets", []) if a["name"] == NAME]
    if not hit:
        sys.exit("❌ 回读没找到附件")
    a = hit[0]
    digest = (a.get("digest") or "").replace("sha256:", "")
    print(f"远端 size={a['size']}  digest={digest[:24]}…")
    ok = (a["size"] == size) and (digest == local_sha)
    print("✅ 字节数与 sha256 全部一致" if ok else "❌ 不一致，别发出去")
    print("\nRelease 现在挂着：")
    for x in check["assets"]:
        print(f"  · {x['name']:34} {x['size']:>9}  {(x.get('digest') or '')[:20]}")
    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    main()
