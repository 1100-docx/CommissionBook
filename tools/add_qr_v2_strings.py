#!/usr/bin/env python3
"""把「二维码加密传输 v2」（2026-12-09）新增的文案补进 5 份 Localizable.strings。

key = 简体中文原文（String(localized:) 的 key）；带插值的按 Swift 自动生成的格式写：
%@ = 字符串，%lld = Int。
只补缺的，已有的不动（跟 tools/add_strings.py 一个规矩）。
"""
import re
import sys

LANGS = ["zh-Hans", "zh-TW", "zh-HK", "en-US", "en-GB"]
LINE = re.compile(r'^\s*"((?:[^"\\]|\\.)*)"\s*=\s*"')

NEW = {
    "等了太久没回应": {
        "zh-Hans": "等了太久没回应",
        "zh-TW": "等了太久沒回應",
        "zh-HK": "等咗太耐都冇回應",
        "en-US": "No response after waiting a while",
    },
    "地址不合法": {
        "zh-Hans": "地址不合法",
        "zh-TW": "位址不合法",
        "zh-HK": "地址唔合法",
        "en-US": "That address isn't valid",
    },
    "传输密码至少要 6 位": {
        "zh-Hans": "传输密码至少要 6 位",
        "zh-TW": "傳輸密碼至少要 6 位",
        "zh-HK": "傳輸密碼最少要 6 位",
        "en-US": "The transfer password must be at least 6 characters",
    },
    "生成不了随机盐": {
        "zh-Hans": "生成不了随机盐",
        "zh-TW": "產生不了隨機鹽",
        "zh-HK": "生成唔到隨機鹽",
        "en-US": "Couldn't generate a random salt",
    },
    "没收到对方的确认…": {
        "zh-Hans": "没收到对方的确认…",
        "zh-TW": "沒收到對方的確認…",
        "zh-HK": "收唔到對方嘅確認…",
        "en-US": "No confirmation from the other phone…",
    },
    "已发出，等对方确认…": {
        "zh-Hans": "已发出，等对方确认…",
        "zh-TW": "已送出，等對方確認…",
        "zh-HK": "已發出，等對方確認…",
        "en-US": "Sent — waiting for the other phone to confirm…",
    },
    "传输完成": {
        "zh-Hans": "传输完成",
        "zh-TW": "傳輸完成",
        "zh-HK": "傳輸完成",
        "en-US": "Transfer complete",
    },
    "对方版本较旧，传输未加密": {
        "zh-Hans": "对方版本较旧，传输未加密",
        "zh-TW": "對方版本較舊，傳輸未加密",
        "zh-HK": "對方版本較舊，傳輸未加密",
        "en-US": "The other phone is on an older version — this transfer is NOT encrypted",
    },
    "这张码看不懂（既不是加密码，也不是旧格式的网址）": {
        "zh-Hans": "这张码看不懂（既不是加密码，也不是旧格式的网址）",
        "zh-TW": "這張碼看不懂（既不是加密码，也不是舊格式的網址）",
        "zh-HK": "呢張碼睇唔明（唔係加密碼，又唔係舊格式嘅網址）",
        "en-US": "Can't read this code — it's neither an encrypted transfer code nor an old-style link",
    },
    "试错次数用完了 —— 让对方重新出一张码": {
        "zh-Hans": "试错次数用完了 —— 让对方重新出一张码",
        "zh-TW": "試錯次數用完了 —— 讓對方重新出一張碼",
        "zh-HK": "試錯次數用完喇 —— 叫對方重新出一張碼",
        "en-US": "No attempts left — ask the other phone to show a new code",
    },
    "这张码里的盐不对劲，让对面重新出一张": {
        "zh-Hans": "这张码里的盐不对劲，让对面重新出一张",
        "zh-TW": "這張碼裡的鹽不對勁，讓對面重新出一張",
        "zh-HK": "呢張碼入面嘅鹽有問題，叫對方重新出一張",
        "en-US": "The salt in this code looks wrong — ask the other phone for a new code",
    },
    "正在验证密码…": {
        "zh-Hans": "正在验证密码…",
        "zh-TW": "正在驗證密碼…",
        "zh-HK": "正在驗證密碼…",
        "en-US": "Checking the password…",
    },
    "正在拉取加密数据…": {
        "zh-Hans": "正在拉取加密数据…",
        "zh-TW": "正在取得加密資料…",
        "zh-HK": "正在攞加密資料…",
        "en-US": "Downloading the encrypted data…",
    },
    "密码不对，还能试 %lld 次": {
        "zh-Hans": "密码不对，还能试 %lld 次",
        "zh-TW": "密碼不對，還能試 %lld 次",
        "zh-HK": "密碼唔啱，仲可以試 %lld 次",
        "en-US": "Wrong password — %lld tries left",
    },
    "解密失败：钥匙对不上，或者数据在路上被改过": {
        "zh-Hans": "解密失败：钥匙对不上，或者数据在路上被改过",
        "zh-TW": "解密失敗：金鑰對不上，或者資料在路上被改過",
        "zh-HK": "解密失敗：條鑰匙唔啱，或者資料喺中途俾人改過",
        "en-US": "Decryption failed — the key doesn't match, or the data was altered on the way",
    },
    "已经解开，正在确认…": {
        "zh-Hans": "已经解开，正在确认…",
        "zh-TW": "已經解開，正在確認…",
        "zh-HK": "已經解開，正在確認…",
        "en-US": "Decrypted — confirming with the other phone…",
    },
    "对面说试错太多次，这场已经关了 —— 让旧机重新出码": {
        "zh-Hans": "对面说试错太多次，这场已经关了 —— 让旧机重新出码",
        "zh-TW": "對面說試錯太多次，這場已經關了 —— 讓舊機重新出碼",
        "zh-HK": "對方話試錯太多次，呢場已經關咗 —— 叫舊機重新出碼",
        "en-US": "The other phone says there were too many wrong tries — this session is closed. Ask the old phone for a new code",
    },
    "对面说密码对不上（这张码可能已经重新生成过）": {
        "zh-Hans": "对面说密码对不上（这张码可能已经重新生成过）",
        "zh-TW": "對面說密碼對不上（這張碼可能已經重新產生過）",
        "zh-HK": "對方話密碼唔啱（呢張碼可能已經重新產生過）",
        "en-US": "The other phone says the password doesn't match (the code may have been regenerated)",
    },
    "对面只收加密请求 —— 两边版本可能对不上，让对面更新到最新版": {
        "zh-Hans": "对面只收加密请求 —— 两边版本可能对不上，让对面更新到最新版",
        "zh-TW": "對面只收加密請求 —— 兩邊版本可能對不上，讓對面更新到最新版",
        "zh-HK": "對方只接受加密請求 —— 兩邊版本可能唔夾，叫對方更新到最新版",
        "en-US": "The other phone only accepts encrypted requests — the versions don't match. Ask them to update",
    },
    "密码不会出现在二维码里，也不走网络 —— 两台手机各自手动输入，请当面告诉对方。至少 6 位。": {
        "zh-Hans": "密码不会出现在二维码里，也不走网络 —— 两台手机各自手动输入，请当面告诉对方。至少 6 位。",
        "zh-TW": "密碼不會出現在 QR Code 裡，也不走網路 —— 兩台手機各自手動輸入，請當面告訴對方。至少 6 位。",
        "zh-HK": "密碼唔會出現喺 QR Code 入面，亦都唔會經網絡傳 —— 兩部手機各自手動輸入，請當面話對方知。最少 6 位。",
        "en-US": "The password never goes into the QR code and never touches the network — you type it on both phones, so tell the other person face to face. At least 6 characters.",
    },
    "传输密码": {
        "zh-Hans": "传输密码",
        "zh-TW": "傳輸密碼",
        "zh-HK": "傳輸密碼",
        "en-US": "Transfer password",
    },
    "再输一遍确认": {
        "zh-Hans": "再输一遍确认",
        "zh-TW": "再輸入一次確認",
        "zh-HK": "再入一次確認",
        "en-US": "Type it again to confirm",
    },
    "隐藏密码": {
        "zh-Hans": "隐藏密码",
        "zh-TW": "隱藏密碼",
        "zh-HK": "收埋密碼",
        "en-US": "Hide password",
    },
    "显示密码": {
        "zh-Hans": "显示密码",
        "zh-TW": "顯示密碼",
        "zh-HK": "顯示密碼",
        "en-US": "Show password",
    },
    "密码太短，至少要 6 位": {
        "zh-Hans": "密码太短，至少要 6 位",
        "zh-TW": "密碼太短，至少要 6 位",
        "zh-HK": "密碼太短，最少要 6 位",
        "en-US": "Password too short — at least 6 characters",
    },
    "两次输的不一样": {
        "zh-Hans": "两次输的不一样",
        "zh-TW": "兩次輸入的不一樣",
        "zh-HK": "兩次入嘅唔一樣",
        "en-US": "The two passwords don't match",
    },
    "生成二维码": {
        "zh-Hans": "生成二维码",
        "zh-TW": "產生 QR Code",
        "zh-HK": "生成 QR Code",
        "en-US": "Generate QR code",
    },
    "设一个传输密码": {
        "zh-Hans": "设一个传输密码",
        "zh-TW": "設一個傳輸密碼",
        "zh-HK": "設一個傳輸密碼",
        "en-US": "Set a transfer password",
    },
    "两台手机要连同一个 Wi-Fi。码里没有密码 —— 对方那台要手动输你刚设的这个密码才解得开。这张码 5 分钟一换，到点自动生成新的；传过一次（或试错 3 次）之后这张就作废。": {
        "zh-Hans": "两台手机要连同一个 Wi-Fi。码里没有密码 —— 对方那台要手动输你刚设的这个密码才解得开。这张码 5 分钟一换，到点自动生成新的；传过一次（或试错 3 次）之后这张就作废。",
        "zh-TW": "兩台手機要連同一個 Wi-Fi。碼裡沒有密碼 —— 對方那台要手動輸入你剛設的這個密碼才解得開。這張碼 5 分鐘換一次，到點自動產生新的；傳過一次（或試錯 3 次）之後這張就作廢。",
        "zh-HK": "兩部手機要連同一個 Wi-Fi。碼入面冇密碼 —— 對方嗰部要手動輸入你啱啱設嘅密碼先解得開。呢張碼 5 分鐘換一次，夠鐘自動生成新嘅；傳過一次（或者試錯 3 次）之後呢張就作廢。",
        "en-US": "Both phones must be on the same Wi-Fi. The code contains no password — the other phone has to type the password you just set. The code rotates every 5 minutes; once it has been used (or after 3 wrong tries) it's dead.",
    },
    "数据已经发过去了，等对面回一句「收到了」才算完成。": {
        "zh-Hans": "数据已经发过去了，等对面回一句「收到了」才算完成。",
        "zh-TW": "資料已經送過去了，等對面回一句「收到了」才算完成。",
        "zh-HK": "資料已經送咗過去，等對方回一句「收到喇」先算完成。",
        "en-US": "The data is on its way — it only counts as done when the other phone says it got it.",
    },
    "对方已经收到并解开了，可以让对方核对一下条数。": {
        "zh-Hans": "对方已经收到并解开了，可以让对方核对一下条数。",
        "zh-TW": "對方已經收到並解開了，可以讓對方核對一下筆數。",
        "zh-HK": "對方已經收到並且解開咗，可以叫對方對一對數。",
        "en-US": "The other phone has it and decrypted it — have them check the record count.",
    },
    "数据可能已经过去了，但对面没回话 —— 让对方重试一次，或者点下面「重新出码」再来一张。": {
        "zh-Hans": "数据可能已经过去了，但对面没回话 —— 让对方重试一次，或者点下面「重新出码」再来一张。",
        "zh-TW": "資料可能已經過去了，但對面沒回話 —— 讓對方重試一次，或者點下面「重新出碼」再來一張。",
        "zh-HK": "資料可能已經過咗去，但對方冇回話 —— 叫對方試多次，或者撳下面「重新出碼」再嚟一張。",
        "en-US": "The data may have arrived, but the other phone hasn't answered — ask them to retry, or tap \"New code\" below.",
    },
    "这张码过期了 —— 点「重新出码」再来一张。": {
        "zh-Hans": "这张码过期了 —— 点「重新出码」再来一张。",
        "zh-TW": "這張碼過期了 —— 點「重新出碼」再來一張。",
        "zh-HK": "呢張碼過咗期 —— 撳「重新出碼」再嚟一張。",
        "en-US": "This code has expired — tap \"New code\" for a fresh one.",
    },
    "同一个密码可以继续用 —— 只是换一张新码。": {
        "zh-Hans": "同一个密码可以继续用 —— 只是换一张新码。",
        "zh-TW": "同一個密碼可以繼續用 —— 只是換一張新碼。",
        "zh-HK": "同一個密碼可以繼續用 —— 只係換一張新碼。",
        "en-US": "You can keep the same password — this just makes a new code.",
    },
    "对方那台手机设了传输密码 —— 问一下他，手输进来。密码不在二维码里，也不走网络。": {
        "zh-Hans": "对方那台手机设了传输密码 —— 问一下他，手输进来。密码不在二维码里，也不走网络。",
        "zh-TW": "對方那台手機設了傳輸密碼 —— 問一下他，手動輸入。密碼不在 QR Code 裡，也不走網路。",
        "zh-HK": "對方嗰部手機設咗傳輸密碼 —— 問吓佢，手動入。密碼唔喺 QR Code 入面，亦都唔會經網絡傳。",
        "en-US": "The other phone set a transfer password — ask them and type it in. The password isn't in the QR code and never goes over the network.",
    },
    "还能试 %lld 次": {
        "zh-Hans": "还能试 %lld 次",
        "zh-TW": "還能試 %lld 次",
        "zh-HK": "仲可以試 %lld 次",
        "en-US": "%lld tries left",
    },
    "解开并接收": {
        "zh-Hans": "解开并接收",
        "zh-TW": "解開並接收",
        "zh-HK": "解開並接收",
        "en-US": "Unlock and receive",
    },
    "输入传输密码": {
        "zh-Hans": "输入传输密码",
        "zh-TW": "輸入傳輸密碼",
        "zh-HK": "輸入傳輸密碼",
        "en-US": "Enter transfer password",
    },
    "仍然继续": {
        "zh-Hans": "仍然继续",
        "zh-TW": "仍然繼續",
        "zh-HK": "仍然繼續",
        "en-US": "Continue anyway",
    },
    "这张码是旧版 App 出的，数据走的是明文 HTTP —— 同一个 Wi-Fi 下，别人能抓到整份账本。确定还要继续吗？": {
        "zh-Hans": "这张码是旧版 App 出的，数据走的是明文 HTTP —— 同一个 Wi-Fi 下，别人能抓到整份账本。确定还要继续吗？",
        "zh-TW": "這張碼是舊版 App 出的，資料走的是明文 HTTP —— 同一個 Wi-Fi 下，別人能抓到整份帳本。確定還要繼續嗎？",
        "zh-HK": "呢張碼係舊版 App 出嘅，資料走明文 HTTP —— 同一個 Wi-Fi 之下，其他人可以捉到成個帳本。你確定要繼續？",
        "en-US": "This code came from an older version of the app, and the data goes over plain HTTP — anyone on the same Wi-Fi can grab your whole ledger. Continue anyway?",
    },
}

HEADER = "\n/* 2026-12-09 加：二维码传输改成密码加密传输（v2）—— 设密码 / 输密码 / 等确认 / 旧码未加密提示 */\n"


def keys_of(path):
    out = set()
    with open(path, encoding="utf-8") as fh:
        for line in fh:
            m = LINE.match(line)
            if m:
                out.add(m.group(1))
    return out


def main():
    total = 0
    for lang in LANGS:
        path = f"{lang}.lproj/Localizable.strings"
        have = keys_of(path)
        # en-GB 跟 en-US 只差美式拼写，新文案里没有需要区分的词，直接沿用
        src = "en-US" if lang == "en-GB" else lang
        todo = [(k, v[src]) for k, v in NEW.items() if k not in have]
        if not todo:
            print(f"{lang:<8} 不用补")
            continue
        with open(path, "a", encoding="utf-8") as fh:
            fh.write(HEADER)
            for k, v in todo:
                fh.write('"%s" = "%s";\n' % (k, v.replace('"', '\\"')))
        print(f"{lang:<8} 补了 {len(todo)} 条")
        total += len(todo)
    print(f"\n共补 {total} 条")

    after = {lang: keys_of(f"{lang}.lproj/Localizable.strings") for lang in LANGS}
    diff = set.union(*after.values()) - set.intersection(*after.values())
    print("五份键集", "一致 ✅" if not diff else f"不一致 ❌ 差 {sorted(diff)[:6]}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
