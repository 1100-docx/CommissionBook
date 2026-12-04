#!/usr/bin/env python3
"""
按**安卓 BackupCrypto.kt 的算法**生成测试信封（独立实现，不碰 CryptoKit）。
用来证明 iOS 侧的 seal/open 跟安卓一个口径：Swift 解得开 Python 封的、
Python 也解得开 Swift 封的。

用法：
    /tmp/cbvenv/bin/python tools/backup_crypto_vector.py make
    /tmp/cbvenv/bin/python tools/backup_crypto_vector.py check <swift 封出来的文件>
"""
import base64, hashlib, json, sys

from cryptography.hazmat.primitives.ciphers.aead import AESGCM

ITER = 200_000
PLAIN = ('{"commissions":[{"client":"测试客户","amount":1234.5,"note":"备注 ✓",'
         '"date":757382400,"photos":[{"name":"p1.jpg"}]}],'
         '"artistNotes":{"阿蓝":"老客户"},"phrases":["稍等我看下排期"]}')
ASCII_PWD = "hello123"
CJK_PWD = "密码abc123"          # 非 ASCII，专门验 UTF-8 字节口径


def key_of(password: str, salt: bytes, iterations: int = ITER) -> bytes:
    # Java/Conscrypt 的 PBKDF2 也是按 UTF-8 取密码字节
    return hashlib.pbkdf2_hmac("sha256", password.encode("utf-8"), salt, iterations, 32)


def seal(plain: str, password: str, salt: bytes, nonce: bytes) -> dict:
    key = key_of(password, salt)
    blob = AESGCM(key).encrypt(nonce, plain.encode("utf-8"), None)   # ct || tag(16)
    b64 = lambda b: base64.b64encode(b).decode()
    return {
        "format": "commissionbook-backup", "v": 1, "enc": "AES-256-GCM",
        "kdf": "PBKDF2-SHA256", "iter": ITER,
        "salt": b64(salt), "nonce": b64(nonce), "data": b64(blob),
    }


def cmd_make():
    salt = bytes(range(16))
    nonce = bytes(range(100, 112))
    env = seal(PLAIN, ASCII_PWD, salt, nonce)
    with open("/tmp/cb_plain.json", "w", encoding="utf-8") as f:
        f.write(PLAIN)
    with open("/tmp/cb_android_envelope.json", "w", encoding="utf-8") as f:
        json.dump(env, f, ensure_ascii=False, indent=2)
    # 第二个向量：中文密码
    env2 = seal(PLAIN, CJK_PWD, bytes(range(20, 36)), bytes(range(200, 212)))
    with open("/tmp/cb_android_envelope_cjk.json", "w", encoding="utf-8") as f:
        json.dump(env2, f, ensure_ascii=False, indent=2)
    print("✅ 生成 /tmp/cb_android_envelope.json（ASCII 密码）"
          f"  data={len(base64.b64decode(env['data']))} 字节"
          f"（明文 {len(PLAIN.encode())} + tag 16 = {len(PLAIN.encode()) + 16}）")
    print("✅ 生成 /tmp/cb_android_envelope_cjk.json（中文密码）")


def cmd_check(path: str):
    """Python 当安卓，解开 Swift 封出来的那份"""
    text = open(path, encoding="utf-8").read()
    env = json.loads(text)
    need = {"format", "v", "enc", "kdf", "iter", "salt", "nonce", "data"}
    missing = need - set(env)
    assert not missing, f"缺键: {missing}"
    assert env["iter"] == ITER, f"iter 应为 {ITER}，实为 {env['iter']}"
    salt = base64.b64decode(env["salt"])
    nonce = base64.b64decode(env["nonce"])
    blob = base64.b64decode(env["data"])
    assert len(salt) == 16, f"salt 应 16 字节，实为 {len(salt)}"
    assert len(nonce) == 12, f"nonce 应 12 字节，实为 {len(nonce)}"
    plain = AESGCM(key_of(CJK_PWD, salt)).decrypt(nonce, blob, None).decode("utf-8")
    assert plain == PLAIN, "解出来的明文跟原文不一致"
    print(f"✅ Python（按安卓算法）解得开 Swift 封的那份：{len(blob)} 字节密文 → "
          f"{len(plain)} 字节明文，逐字相同")


if __name__ == "__main__":
    if len(sys.argv) >= 2 and sys.argv[1] == "make":
        cmd_make()
    elif len(sys.argv) >= 3 and sys.argv[1] == "check":
        cmd_check(sys.argv[2])
    else:
        print(__doc__)
        sys.exit(2)
