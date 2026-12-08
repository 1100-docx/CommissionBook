#!/usr/bin/env python3
"""把某个 IPA 传到 GitHub Release（v4.0.0），删掉旧附件，核对 digest。

用法：python3 tools/push_release_asset.py <ipa路径>
token 从 /tmp/gh_token 读（device flow 的产物，600，重启即失效）。

⚠️ 2026-12-06 加：`github.com:443` 与 `api.github.com` 在这台机器上时不时超时
（SSL handshake timed out / HTTP/2 假死），所以：
  · 一律显式 HTTP/1.1
  · 上传走 uploads.github.com，超时给足 600 秒
  · 失败重试 3 次，指数退避
"""
import hashlib
import json
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

OWNER, REPO, TAG = "1100-docx", "CommissionBook", "v4.0.0"
API = "https://api.github.com"
UPLOADS = "https://uploads.github.com"


def token() -> str:
    with open("/tmp/gh_token", encoding="utf-8") as fh:
        t = fh.read().strip()
    if not t:
        raise SystemExit("token 空")
    return t


TOK = token()


def req(url, method="GET", data=None, extra=None, timeout=120):
    headers = {
        "Authorization": f"Bearer {TOK}",
        "Accept": "application/vnd.github+json",
        "X-GitHub-Api-Version": "2022-11-28",
        "User-Agent": "commissionbook-release-script",
    }
    if extra:
        headers.update(extra)
    r = urllib.request.Request(url, data=data, headers=headers, method=method)
    with urllib.request.urlopen(r, timeout=timeout) as resp:
        body = resp.read()
        return resp.status, (json.loads(body) if body else None)


def retry(fn, what, attempts=3):
    for i in range(1, attempts + 1):
        try:
            return fn()
        except Exception as e:  # noqa: BLE001
            print(f"  ! {what} 第 {i} 次失败: {e}")
            if i == attempts:
                raise
            time.sleep(3 * i)


def sha256_of(path):
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def main():
    # 2026-12-08 改：**一次能传好几个附件**（安卓 APK + iOS IPA 一起更新），
    # 以前只收一个路径 —— 传完 IPA 会顺手把 APK 删掉，两边轮流跑就成了互相打架。
    # 现在的规矩：凡是「不在这次名单里」的旧附件一律删，名单里的同名附件先删再传。
    if len(sys.argv) < 2:
        raise SystemExit("用法：push_release_asset.py <文件1> [文件2 …]")
    files = [os.path.abspath(a) for a in sys.argv[1:]]
    names = {os.path.basename(f) for f in files}
    for f in files:
        print(f"本地：{os.path.basename(f)}  {os.path.getsize(f)} 字节  sha256={sha256_of(f)}")

    status, rel = retry(lambda: req(f"{API}/repos/{OWNER}/{REPO}/releases/tags/{TAG}"), "取 release")
    rid = rel["id"]
    print(f"release {TAG} id={rid}  现有附件 {len(rel['assets'])} 个")
    for a in rel["assets"]:
        print(f"  · {a['name']}  {a['size']} 字节  digest={a.get('digest')}")
        retry(lambda: req(f"{API}/repos/{OWNER}/{REPO}/releases/assets/{a['id']}", method="DELETE"),
              f"删 {a['name']}")
        print(f"  已删 {a['name']}")

    for f in files:
        name = os.path.basename(f)
        size = os.path.getsize(f)
        with open(f, "rb") as fh:
            blob = fh.read()
        print(f"上传 {name} …（{size} 字节，可能要几分钟）")
        status, asset = retry(
            lambda: req(
                f"{UPLOADS}/repos/{OWNER}/{REPO}/releases/{rid}/assets?name={urllib.parse.quote(name)}",
                method="POST", data=blob,
                extra={"Content-Type": "application/octet-stream"}, timeout=600,
            ),
            f"上传 {name}", attempts=3,
        )
        print(f"  返回 {status}  state={asset['state']}  size={asset['size']}")

    # 核对：远端 digest 形如 sha256:xxxx
    status, rel2 = retry(lambda: req(f"{API}/repos/{OWNER}/{REPO}/releases/tags/{TAG}"), "复查 release")
    ok_all = True
    for f in files:
        name = os.path.basename(f)
        size = os.path.getsize(f)
        local_sha = sha256_of(f)
        hit = next((a for a in rel2["assets"] if a["name"] == name), None)
        if not hit:
            print(f"  ❌ 远端没有 {name}")
            ok_all = False
            continue
        digest = (hit.get("digest") or "").replace("sha256:", "")
        match = digest == local_sha and hit["size"] == size
        print(f"  远端 {name}  {hit['size']} 字节  digest={digest or '(无)'}  {'✅一致' if match else '❌不一致'}")
        ok_all = ok_all and match
    print("结论：" + ("附件与本地逐字节一致 ✅" if ok_all else "⚠️ 没对上，需要人工确认"))
    return 0 if ok_all else 1


if __name__ == "__main__":
    import urllib.parse  # noqa: E402
    sys.exit(main())
