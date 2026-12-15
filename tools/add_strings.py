#!/usr/bin/env python3
"""把这次新增的文案补进三份 Localizable.strings（只补缺的，已有的不动）。

用法：python3 tools/add_strings.py [--check]
  --check  只体检：报告三份语言包的键集是否一致、还缺哪些
"""
import re
import sys

# ⚠️ 2026-12-04：原来只有 3 种。原版 3.9.48 是 **5 种**
#    （en-GB / en-US / zh-Hans / zh-HK / zh-TW），重建时把 en-GB 和 zh-HK 丢了，
#    逸风报的「重大 bug」。补回来的两份由 `gen_extra_locales.py` 生成。
LANGS = ["zh-Hans", "zh-TW", "zh-HK", "en-US", "en-GB"]

# 新文案只写简繁英三份也行，缺的语言按这张表顶：港式先跟台湾、英式先跟美式
FALLBACK = {"zh-HK": "zh-TW", "en-GB": "en-US"}

# 新增文案：以简体原文为 key，三语对照
# ⚠️ 带插值的要写成 %@（字符串）/ %lld（整数），跟 Swift 自动生成的 key 对上。
NEW = {
    # ---- 2026-12-04：备份加密（分享备份要设密码）----
    "分享备份（加密 · 发给自己 / 微信）": {
        "zh-Hans": "分享备份（加密 · 发给自己 / 微信）",
        "zh-TW": "分享備份（加密 · 傳給自己 / 微信）",
        "en-US": "Share Backup (Encrypted · to yourself / WeChat)",
    },
    "已加密写出 ✓ %@": {
        "zh-Hans": "已加密写出 ✓ %@",
        "zh-TW": "已加密寫出 ✓ %@",
        "en-US": "Encrypted and saved ✓ %@",
    },
    "加密写出失败 —— 看一眼存储空间还剩多少": {
        "zh-Hans": "加密写出失败 —— 看一眼存储空间还剩多少",
        "zh-TW": "加密寫出失敗 —— 看一下儲存空間還剩多少",
        "en-US": "Encryption failed — check how much storage is left",
    },
    "加密备份 · 要密码": {
        "zh-Hans": "加密备份 · 要密码",
        "zh-TW": "加密備份 · 需要密碼",
        "en-US": "Encrypted backup · password needed",
    },
    "密码不对，或者这份文件坏了 —— **现有数据一点都没动**": {
        "zh-Hans": "密码不对，或者这份文件坏了 —— **现有数据一点都没动**",
        "zh-TW": "密碼不對，或這份檔案壞了 —— **現有資料一點都沒動**",
        "en-US": "Wrong password, or the file is damaged — **your existing data was not touched**",
    },
    "备份密码": {
        "zh-Hans": "备份密码",
        "zh-TW": "備份密碼",
        "en-US": "Backup password",
    },
    "密码（至少 6 位）": {
        "zh-Hans": "密码（至少 6 位）",
        "zh-TW": "密碼（至少 6 位）",
        "en-US": "Password (6+ characters)",
    },
    "再输一次": {
        "zh-Hans": "再输一次",
        "zh-TW": "再輸入一次",
        "en-US": "Type it again",
    },
    "给这份备份设个密码": {
        "zh-Hans": "给这份备份设个密码",
        "zh-TW": "給這份備份設個密碼",
        "en-US": "Set a password for this backup",
    },
    "设个备份密码": {
        "zh-Hans": "设个备份密码",
        "zh-TW": "設定備份密碼",
        "en-US": "Set Backup Password",
    },
    "加密导出": {
        "zh-Hans": "加密导出",
        "zh-TW": "加密匯出",
        "en-US": "Encrypt & Export",
    },
    "解密": {
        "zh-Hans": "解密",
        "zh-TW": "解密",
        "en-US": "Decrypt",
    },
    "继续": {
        "zh-Hans": "继续",
        "zh-TW": "繼續",
        "en-US": "Continue",
    },
    "还差 %lld 位": {
        "zh-Hans": "还差 %lld 位",
        "zh-TW": "還差 %lld 位",
        "en-US": "%lld more characters needed",
    },
    "密码至少要 %lld 位": {
        "zh-Hans": "密码至少要 %lld 位",
        "zh-TW": "密碼至少要 %lld 位",
        "en-US": "Password must be at least %lld characters",
    },
    "两次输的不一样，再对一遍": {
        "zh-Hans": "两次输的不一样，再对一遍",
        "zh-TW": "兩次輸入的不一樣，再對一次",
        "en-US": "The two entries don't match — check again",
    },
    "加了密码的备份，只有知道密码的人才能打开。安卓版和 iOS 版是同一个加密格式，两边互解。": {
        "zh-Hans": "加了密码的备份，只有知道密码的人才能打开。安卓版和 iOS 版是同一个加密格式，两边互解。",
        "zh-TW": "加了密碼的備份，只有知道密碼的人才能打開。Android 版和 iOS 版是同一個加密格式，兩邊互解。",
        "en-US": "An encrypted backup can only be opened by someone who knows the password. Android and iOS use the same format, so either side can open it.",
    },
    "⚠️ 密码**没有找回**。忘了就永久打不开这份文件 —— 建议用你自己记得住、但别人猜不到的一串。": {
        "zh-Hans": "⚠️ 密码**没有找回**。忘了就永久打不开这份文件 —— 建议用你自己记得住、但别人猜不到的一串。",
        "zh-TW": "⚠️ 密碼**沒有找回**。忘了就永久打不開這份檔案 —— 建議用你自己記得住、但別人猜不到的一串。",
        "en-US": "⚠️ There is **no password recovery**. Forget it and this file can never be opened — pick something you'll remember but others can't guess.",
    },
    "这份备份加密了": {
        "zh-Hans": "这份备份加密了",
        "zh-TW": "這份備份加密了",
        "en-US": "This backup is encrypted",
    },
    "分享前先看一眼": {
        "zh-Hans": "分享前先看一眼",
        "zh-TW": "分享前先看一眼",
        "en-US": "A Quick Look Before Sharing",
    },
    "这份备份里有你的约稿记录、金额、备注、画师联系方式和参考图。\\n\\n下一步给它设个密码（跟安卓版同一个加密格式），设好之后只有知道密码的人能打开 —— 请把密码记牢。": {
        "zh-Hans": "这份备份里有你的约稿记录、金额、备注、画师联系方式和参考图。\\n\\n下一步给它设个密码（跟安卓版同一个加密格式），设好之后只有知道密码的人才能打开 —— 请把密码记牢。",
        "zh-TW": "這份備份裡有你的約稿記錄、金額、備註、畫師聯絡方式和參考圖。\\n\\n下一步給它設個密碼（跟 Android 版同一個加密格式），設好之後只有知道密碼的人才能打開 —— 請把密碼記牢。",
        "en-US": "This backup contains your commission records, amounts, notes, artist contacts and reference images.\\n\\nNext you'll set a password for it (same encrypted format as the Android version) — after that only someone with the password can open it. Remember that password.",
    },
    "用导出这份备份时设的那个密码来打开。密码不对就什么都读不出来 —— **现有数据不会被改动**。": {
        "zh-Hans": "用导出这份备份时设的那个密码来打开。密码不对就什么都读不出来 —— **现有数据不会被改动**。",
        "zh-TW": "用匯出這份備份時設的那個密碼來打開。密碼不對就什麼都讀不出來 —— **現有資料不會被改動**。",
        "en-US": "Open it with the password you set when exporting this backup. A wrong password reads nothing — **your existing data is not modified**.",
    },
    "点哪一份就恢复哪一份。「约稿账本」这一层和里面的「约稿账本备份」文件夹都会扫。标橙色的：空的（0 条）、读不出来的，或者**加密的**（下一步会让你输密码）。": {
        "zh-Hans": "点哪一份就恢复哪一份。「约稿账本」这一层和里面的「约稿账本备份」文件夹都会扫。标橙色的：空的（0 条）、读不出来的，或者**加密的**（下一步会让你输密码）。",
        "zh-TW": "點哪一份就恢復哪一份。「約稿賬本」這一層和裡面的「約稿賬本備份」資料夾都會掃。標橘色的：空的（0 筆）、讀不出來的，或者**加密的**（下一步會讓你輸入密碼）。",
        "en-US": "Tap a file to restore it. Both the 「约稿账本」 folder and the 「约稿账本备份」 folder inside it are scanned. Orange rows are: empty (0 records), unreadable, or **encrypted** (you'll be asked for the password next).",
    },
    # ---- 隐私政策第八版（第六节改了三段）----
    "最后更新：2026 年 12 月 4 日（第八版 —— 分享备份可以设密码了）": {
        "zh-Hans": "最后更新：2026 年 12 月 4 日（第八版 —— 分享备份可以设密码了）",
        "zh-TW": "最後更新：2026 年 12 月 4 日（第八版 —— 分享備份可以設密碼了）",
        "en-US": "Last updated: December 4, 2026 (v8 — sharing a backup can now be password-protected)",
    },
    "· **「分享备份」出去的那一份必须设密码**（至少 6 位，AES-256-GCM + PBKDF2 20 万次）：设了密码，文件里存的就是密文，只有知道密码的人才打得开。安卓版和 iOS 版用的是同一个加密格式，两边可以互解。": {
        "zh-Hans": "· **「分享备份」出去的那一份必须设密码**（至少 6 位，AES-256-GCM + PBKDF2 20 万次）：设了密码，文件里存的就是密文，只有知道密码的人才打得开。安卓版和 iOS 版用的是同一个加密格式，两边可以互解。",
        "zh-TW": "· **透過「分享備份」送出去的那一份必須設密碼**（至少 6 位，AES-256-GCM + PBKDF2 20 萬次）：設了密碼，檔案裡存的就是密文，只有知道密碼的人才打得開。Android 版和 iOS 版用的是同一個加密格式，兩邊可以互解。",
        "en-US": "· **Anything sent out via \"Share Backup\" must be password-protected** (6+ characters, AES-256-GCM + PBKDF2 with 200,000 rounds): with a password set, the file holds ciphertext that only someone with the password can open. Android and iOS use the same encrypted format and can open each other's files.",
    },
    "· **密码没有找回**：忘了就永久打不开那份文件，App 也帮不了你。密码只在你手上的那台设备里用一次就丢，不存进系统、不上传，所以别指望能查到。": {
        "zh-Hans": "· **密码没有找回**：忘了就永久打不开那份文件，App 也帮不了你。密码只在你手上的那台设备里用一次就丢，不存进系统、不上传，所以别指望能查到。",
        "zh-TW": "· **密碼沒有找回**：忘了就永久打不開那份檔案，App 也幫不了你。密碼只在你手上的那台裝置裡用一次就丟，不存進系統、不上傳，所以別指望能查到。",
        "en-US": "· **There is no password recovery**: forget it and the file can never be opened — the App can't help. The password is used once on your device and then discarded; it is not stored in the system and never uploaded, so there is nowhere to look it up.",
    },
    "· **不设密码的备份是明文的**：「立即备份一份」和 App 自动留在本机的快照都不套密码 —— 它们不出手机。这类文件里有你的约稿记录、金额、备注、画师联系方式，参考图也在里头（base64 编码）。一旦把它发给别人，就等于把这些全交出去，请自己收好。": {
        "zh-Hans": "· **不设密码的备份是明文的**：「立即备份一份」和 App 自动留在本机的快照都不套密码 —— 它们不出手机。这类文件里有你的约稿记录、金额、备注、画师联系方式，参考图也在里头（base64 编码）。一旦把它发给别人，就等于把这些全交出去，请自己收好。",
        "zh-TW": "· **不設密碼的備份是明文的**：「立即備份一份」和 App 自動留在本機的快照都不套密碼 —— 它們不出手機。這類檔案裡有你的約稿記錄、金額、備註、畫師聯絡方式，參考圖也在裡頭（base64 編碼）。一旦把它發給別人，就等於把這些全交出去，請自己收好。",
        "en-US": "· **Backups without a password are plaintext**: \"Back up now\" and the automatic on-device snapshots are not encrypted — they never leave your phone. Such files contain your commission records, amounts, notes and artist contacts, plus reference images (base64-encoded). Send one to someone and you hand all of that over.",
    },
    "· 加密的那份发给别人时，密码要**另外**告诉他 —— 别把密码和文件放在同一条消息里，那样等于没加密": {
        "zh-Hans": "· 加密的那份发给别人时，密码要**另外**告诉他 —— 别把密码和文件放在同一条消息里，那样等于没加密",
        "zh-TW": "· 把加密的那份發給別人時，密碼要**另外**告訴他 —— 別把密碼和檔案放在同一條訊息裡，那樣等於沒加密",
        "en-US": "· When sending an encrypted backup, pass the password **separately** — never in the same message as the file, or the encryption buys you nothing",
    },
    # ---- 帮助页那两条（跟着备份加密一起改的）----
    "发出去之前会让你设个密码（至少 6 位），文件里存的是密文 —— 只有知道密码的人才打得开，安卓版也能解。⚠️ 密码没有找回，忘了就永久打不开。": {
        "zh-Hans": "发出去之前会让你设个密码（至少 6 位），文件里存的是密文 —— 只有知道密码的人才打得开，安卓版也能解。⚠️ 密码没有找回，忘了就永久打不开。",
        "zh-TW": "送出去之前會讓你設個密碼（至少 6 位），檔案裡存的是密文 —— 只有知道密碼的人才打得開，Android 版也能解。⚠️ 密碼沒有找回，忘了就永久打不開。",
        "en-US": "You'll be asked to set a password (6+ characters) before sending — the file holds ciphertext that only someone with the password can open, and the Android version can open it too. ⚠️ There is no recovery if you forget it.",
    },
    "会列出一份候选单让你自己挑。标橙色的有三种：空的（0 条）、读不出来的、加密的（要输密码）。": {
        "zh-Hans": "会列出一份候选单让你自己挑。标橙色的有三种：空的（0 条）、读不出来的、加密的（要输密码）。",
        "zh-TW": "會列出一份候選清單讓你自己挑。標橘色的有三種：空的（0 筆）、讀不出來的、加密的（要輸入密碼）。",
        "en-US": "A list of candidates is shown so you can pick one. Orange rows come in three kinds: empty (0 records), unreadable, or encrypted (password required).",
    },
    # ---- 隐私政策第九版：语言列表按 5 种逐一列出 ----
    "内置 5 套语言包（简体中文 / 繁體中文（台灣）/ 繁體中文（香港）/ English (US) / English (GB)）随安装文件一起打包，不联网下载，也不上传任何内容。": {
        "zh-Hans": "内置 5 套语言包（简体中文 / 繁體中文（台灣）/ 繁體中文（香港）/ English (US) / English (GB)）随安装文件一起打包，不联网下载，也不上传任何内容。",
        "zh-TW": "內建 5 套語言包（簡體中文 / 繁體中文（台灣）/ 繁體中文（香港）/ English (US) / English (GB)）隨安裝檔一起打包，不連網下載，也不上傳任何內容。",
        "zh-HK": "內置 5 套語言包（簡體中文 / 繁體中文（台灣）/ 繁體中文（香港）/ English (US) / English (GB)）跟安裝檔一齊打包，唔會上網下載，亦唔會上傳任何內容。",
        "en-US": "Five language packs (Simplified Chinese / Traditional Chinese (Taiwan) / Traditional Chinese (Hong Kong) / English (US) / English (GB)) ship inside the app — nothing is downloaded over the network and nothing is uploaded.",
        "en-GB": "Five language packs (Simplified Chinese / Traditional Chinese (Taiwan) / Traditional Chinese (Hong Kong) / English (US) / English (GB)) ship inside the app — nothing is downloaded over the network and nothing is uploaded.",
    },
    "最后更新：2026 年 12 月 4 日（第九版 —— 语言列表按 5 种逐一列出，跟实际打包一致）": {
        "zh-Hans": "最后更新：2026 年 12 月 4 日（第九版 —— 语言列表按 5 种逐一列出，跟实际打包一致）",
        "zh-TW": "最後更新：2026 年 12 月 4 日（第九版 —— 語言列表按 5 種逐一列出，跟實際打包一致）",
        "zh-HK": "最後更新：2026 年 12 月 4 日（第九版 —— 語言列表按 5 種逐一列出，同實際打包一致）",
        "en-US": "Last updated: December 4, 2026 (v9 — the language list now names all five languages that actually ship)",
        "en-GB": "Last updated: 4 December 2026 (v9 — the language list now names all five languages that actually ship)",
    },

    # ---- 2026-12-14：主题颜色（4 套固定色 + 跟随图标）----
    # ⚠️ 「冰蓝 / 薄荷 / 樱粉」3 条**已经在包里**（换图标那四套用的就是这三个 key），
    #    这里只补没出现过的三条新词 + 「紫罗」。
    "紫罗": {
        "zh-Hans": "紫罗",
        "zh-TW": "紫羅",
        "zh-HK": "紫羅",
        "en-US": "Violet",
        "en-GB": "Violet",
    },
    "主题颜色": {
        "zh-Hans": "主题颜色",
        "zh-TW": "主題顏色",
        "zh-HK": "主題顏色",
        "en-US": "Theme colour",
        "en-GB": "Theme colour",
    },
    "跟随图标": {
        "zh-Hans": "跟随图标",
        "zh-TW": "跟隨圖示",
        "zh-HK": "跟隨圖示",
        "en-US": "Match app icon",
        "en-GB": "Match app icon",
    },
    # ---- 2026-12-14 第二轮：自定义主题色 ----
    "自定义": {
        "zh-Hans": "自定义",
        "zh-TW": "自訂",
        "zh-HK": "自訂",
        "en-US": "Custom",
        "en-GB": "Custom",
    },
    "自定义颜色": {
        "zh-Hans": "自定义颜色",
        "zh-TW": "自訂顏色",
        "zh-HK": "自訂顏色",
        "en-US": "Custom colour",
        "en-GB": "Custom colour",
    },
    "四套配色加一个自定义，挑一套整个界面的主色跟着换 —— 按钮、胶囊、开关、分享卡和年度报告卡都算在内。打开「跟随图标」就自动跟桌面上的图标同一套色。挑的颜色太浅或太深会被自动压到能看清的深浅，所以看着可能跟色盘上那个不完全一样。": {
        "zh-Hans": "四套配色加一个自定义，挑一套整个界面的主色跟着换 —— 按钮、胶囊、开关、分享卡和年度报告卡都算在内。打开「跟随图标」就自动跟桌面上的图标同一套色。挑的颜色太浅或太深会被自动压到能看清的深浅，所以看着可能跟色盘上那个不完全一样。",
        "zh-TW": "四套配色加一個自訂，挑一套整個介面的主色跟著換 —— 按鈕、膠囊、開關、分享卡和年度報告卡都算在內。打開「跟隨圖示」就自動跟桌面上的圖示同一套色。挑的顏色太淺或太深會被自動壓到能看清的深淺，所以看著可能跟色盤上那個不完全一樣。",
        "zh-HK": "四套配色加一個自訂，挑一套成個介面嘅主色跟住換 —— 按鈕、膠囊、開關、分享卡同年度報告卡都計在內。打開「跟隨圖示」就自動跟桌面上嘅圖示同一套色。揀嘅顏色太淺或太深會自動壓到睇得清嘅深淺，所以望落可能同色盤上面嗰個唔完全一樣。",
        "en-US": "Four palettes plus a custom one — pick any and the whole interface recolours: buttons, pills, switches, the share card and the year report card alike. Turn on Match app icon and it follows whatever icon is on your home screen. A colour that is too light or too dark gets nudged to a readable shade, so it may look slightly different from the swatch you picked.",
        "en-GB": "Four palettes plus a custom one — pick any and the whole interface recolours: buttons, pills, switches, the share card and the year report card alike. Turn on Match app icon and it follows whatever icon is on your home screen. A colour that is too light or too dark gets nudged to a readable shade, so it may look slightly different from the swatch you picked.",
    },
    "四套配色，挑一套整个界面的主色跟着换 —— 按钮、胶囊、开关、分享卡和年度报告卡都算在内。打开「跟随图标」就自动跟桌面上的图标同一套色。": {
        "zh-Hans": "四套配色，挑一套整个界面的主色跟着换 —— 按钮、胶囊、开关、分享卡和年度报告卡都算在内。打开「跟随图标」就自动跟桌面上的图标同一套色。",
        "zh-TW": "四套配色，挑一套整個介面的主色跟著換 —— 按鈕、膠囊、開關、分享卡和年度報告卡都算在內。打開「跟隨圖示」就自動跟桌面上的圖示同一套色。",
        "zh-HK": "四套配色，挑一套整個介面的主色跟著換 —— 按鈕、膠囊、開關、分享卡和年度報告卡都算在內。打開「跟隨圖示」就自動跟桌面上的圖示同一套色。",
        "en-US": "Four palettes — pick one and the whole interface recolours: buttons, pills, switches, the share card and the year report card alike. Turn on Match app icon and it follows whatever icon is on your home screen.",
        "en-GB": "Four palettes — pick one and the whole interface recolours: buttons, pills, switches, the share card and the year report card alike. Turn on Match app icon and it follows whatever icon is on your home screen.",
    },
    # ---- 2026-12-15：自定义色改成「原色直出 + 提一句」----
    # ⚠️ 这段说明原来最后一句是「挑的颜色太浅或太深会被自动压到能看清的深浅」——
    #    护栏已经拆了（逸风：选什么颜色就显示什么颜色就好），所以换了一条新文案。
    "四套配色加一个自定义，挑一套整个界面的主色跟着换 —— 按钮、胶囊、开关、分享卡和年度报告卡都算在内。打开「跟随图标」就自动跟桌面上的图标同一套色。自定义的颜色选什么就用什么，不会被偷偷改深改浅。": {
        "zh-Hans": "四套配色加一个自定义，挑一套整个界面的主色跟着换 —— 按钮、胶囊、开关、分享卡和年度报告卡都算在内。打开「跟随图标」就自动跟桌面上的图标同一套色。自定义的颜色选什么就用什么，不会被偷偷改深改浅。",
        "zh-TW": "四套配色加一個自訂，挑一套整個介面的主色跟著換 —— 按鈕、膠囊、開關、分享卡和年度報告卡都算在內。打開「跟隨圖示」就自動跟桌面上的圖示同一套色。自訂的顏色揀什麼就用什麼，不會被偷偷改深改淺。",
        "zh-HK": "四套配色加一個自訂，挑一套成個介面嘅主色跟住換 —— 按鈕、膠囊、開關、分享卡同年度報告卡都計在內。打開「跟隨圖示」就自動跟桌面上嘅圖示同一套色。自訂嘅顏色揀咩就用咩，唔會偷偷改深改淺。",
        "en-US": "Four palettes plus a custom one — pick any and the whole interface recolours: buttons, pills, switches, the share card and the year report card alike. Turn on Match app icon and it follows whatever icon is on your home screen. Whatever colour you pick is used exactly as picked — it is never quietly darkened or lightened.",
        "en-GB": "Four palettes plus a custom one — pick any and the whole interface recolours: buttons, pills, switches, the share card and the year report card alike. Turn on Match app icon and it follows whatever icon is on your home screen. Whatever colour you pick is used exactly as picked — it is never quietly darkened or lightened.",
    },
    "这个颜色在界面上可能会看不太清 —— 颜色照你选的来，这里只提一句。": {
        "zh-Hans": "这个颜色在界面上可能会看不太清 —— 颜色照你选的来，这里只提一句。",
        "zh-TW": "這個顏色在介面上可能會不太看得清 —— 顏色照你揀的來，這裡只提一句。",
        "zh-HK": "呢個顏色喺介面上可能會唔係幾睇得清 —— 顏色照你揀嘅嚟，呢度只提一句。",
        "en-US": "This colour may be hard to read — it is used exactly as you picked it; this is just a heads-up.",
        "en-GB": "This colour may be hard to read — it is used exactly as you picked it; this is just a heads-up.",
    },
    # ---- 2026-12-15 第二轮：加了「暗夜」那一套（配暗夜图标）----
    "正在跟图标同一套色（现在是「%@」）": {
        "zh-Hans": "正在跟图标同一套色（现在是「%@」）",
        "zh-TW": "正在跟圖示同一套色（現在是「%@」）",
        "zh-HK": "而家跟住圖示同一套色（依家係「%@」）",
        "en-US": "Matching the app icon (currently “%@”)",
        "en-GB": "Matching the app icon (currently “%@”)",
    },
    "五套配色加一个自定义，挑一套整个界面的主色跟着换 —— 按钮、胶囊、开关、分享卡和年度报告卡都算在内。「暗夜」那一套跟暗夜图标同一个深灰。打开「跟随图标」就自动跟桌面上的图标同一套色。自定义的颜色选什么就用什么，不会被偷偷改深改浅。": {
        "zh-Hans": "五套配色加一个自定义，挑一套整个界面的主色跟着换 —— 按钮、胶囊、开关、分享卡和年度报告卡都算在内。「暗夜」那一套跟暗夜图标同一个深灰。打开「跟随图标」就自动跟桌面上的图标同一套色。自定义的颜色选什么就用什么，不会被偷偷改深改浅。",
        "zh-TW": "五套配色加一個自訂，挑一套整個介面的主色跟著換 —— 按鈕、膠囊、開關、分享卡和年度報告卡都算在內。「暗夜」那一套跟暗夜圖示同一個深灰。打開「跟隨圖示」就自動跟桌面上的圖示同一套色。自訂的顏色揀什麼就用什麼，不會被偷偷改深改淺。",
        "zh-HK": "五套配色加一個自訂，挑一套成個介面嘅主色跟住換 —— 按鈕、膠囊、開關、分享卡同年度報告卡都計在內。「暗夜」嗰一套同暗夜圖示同一個深灰。打開「跟隨圖示」就自動跟桌面上嘅圖示同一套色。自訂嘅顏色揀咩就用咩，唔會偷偷改深改淺。",
        "en-US": "Five palettes plus a custom one — pick any and the whole interface recolours: buttons, pills, switches, the share card and the year report card alike. Night is the same dark slate as the Night app icon. Turn on Match app icon and it follows whatever icon is on your home screen. Whatever colour you pick is used exactly as picked — it is never quietly darkened or lightened.",
        "en-GB": "Five palettes plus a custom one — pick any and the whole interface recolours: buttons, pills, switches, the share card and the year report card alike. Night is the same dark slate as the Night app icon. Turn on Match app icon and it follows whatever icon is on your home screen. Whatever colour you pick is used exactly as picked — it is never quietly darkened or lightened.",
    },
}

LINE = re.compile(r'^\s*"((?:[^"\\]|\\.)*)"\s*=\s*"')


def keys_of(path):
    out = set()
    with open(path, encoding="utf-8") as fh:
        for line in fh:
            m = LINE.match(line)
            if m:
                out.add(m.group(1))
    return out


def main() -> int:
    check_only = "--check" in sys.argv
    sets = {}
    for lang in LANGS:
        path = f"{lang}.lproj/Localizable.strings"
        sets[lang] = keys_of(path)
        print(f"{lang:<8} 现有 {len(sets[lang])} 条")

    common = set.intersection(*sets.values())
    for lang in LANGS:
        only = sets[lang] - common
        if only:
            print(f"⚠️  {lang} 独有 {len(only)} 条：{sorted(only)[:3]}")

    if check_only:
        return 0

    added_total = 0
    for lang in LANGS:
        path = f"{lang}.lproj/Localizable.strings"
        have = sets[lang]
        if lang in FALLBACK:
            # 港/英式没有专门译文时，先拿繁体台湾 / 美式英文顶着（别留空）
            todo = [(k, v.get(lang) or v[FALLBACK[lang]])
                    for k, v in NEW.items() if k not in have]
        else:
            todo = [(k, v[lang]) for k, v in NEW.items() if k not in have]
        if not todo:
            print(f"{lang:<8} 不用补")
            continue
        with open(path, "a", encoding="utf-8") as fh:
            fh.write("\n/* 2026-12-04 加：备份加密（分享备份要设密码）＋ 隐私政策第八版 */\n")
            for k, v in todo:
                # ⚠️ 值里的双引号必须转义成 \" —— 不然 .strings 直接解析失败
                #    （2026-12-04 踩过：en-US 里两句英文用了裸引号，plutil 报
                #     "Unexpected character at line 1"，编译虽过但这条翻译读不到）
                fh.write(f'"{k}" = "{v.replace(chr(34), chr(92) + chr(34))}";\n')
        print(f"{lang:<8} 补了 {len(todo)} 条：{[k for k, _ in todo]}")
        added_total += len(todo)

    print(f"\n共补 {added_total} 条")
    # 补完再对一次
    after = {lang: keys_of(f"{lang}.lproj/Localizable.strings") for lang in LANGS}
    for lang in LANGS:
        print(f"{lang:<8} 现在 {len(after[lang])} 条")
    diff = set.union(*after.values()) - set.intersection(*after.values())
    print("五份键集", "一致 ✅" if not diff else f"不一致 ❌ 差 {sorted(diff)[:5]}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
