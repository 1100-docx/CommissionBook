//
//  Privacy.swift
//  隐私政策
//
//  ⚠️ 2026-12-03 重写。原来那是 5 行大白话，既不全也不准。现在按**代码实际做的事**重排，
//     一共九节，每一条都能在 App 里照着点得到 —— 页脚那句「这份说明是照代码核出来的」
//     不是修辞，是真的逐条核过。
//
//  ⚠️ 以下这几条**故意没写**，因为代码里没有，写上去就是骗人：
//     （2026-12-04 更新：原来这里记的是「备份加密只有解密、没有加密，所以一律明文」——
//      那半截代码已经补齐，`BackupCrypto.seal/open` 成对，格式跟安卓逐字节对齐，
//      「分享备份」会让人现场设密码。所以第六节那段照实改成：设了密码的是密文、不设的是明文。）
//     · 崩溃记录：`CrashLog` 只有读和清空，**没有任何代码往里写**，崩溃记录页永远是空的。
//       政策里就不提它了，等真接上崩溃捕获再补一节。
//
//  ⚠️ 版面拆两层，跟 Feedback.swift 同一个套路：
//       `PrivacyContent` —— 纯 SwiftUI（不碰 UIKit），为了能离屏渲出对照图
//       `PrivacyPolicyView` —— 外壳：顶栏标题
//

import SwiftUI

// MARK: - 隐私政策

// >>> RENDER:BEGIN —— 这一段要能被离屏渲染脚本原样抽走（只许用 Foundation + SwiftUI）
struct PrivacyContent: View {
    // 版本号（渲对照图时会替成固定值）
    let version: String
    let build: String
    /// 自己带不带 ScrollView。
    ///   true  = 设置里点进来那种（自己滚）
    ///   false = 开屏那道隐私门用（**外面**已经有 ScrollView，它要靠那个滚动位置
    ///           判断「用户读到底了没有」，这里再套一层就测不到了）
    var scrolls: Bool = true

    private var pageBG: Color { Color(.systemGroupedBackground) }
    private var cardBG: Color { Color(.secondarySystemGroupedBackground) }

    // MARK: 排版零件

    private func card<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10, content: content)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 15)
            .background(cardBG, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    /// 文案里带 `**重点**` 的，按 markdown 渲染（不然星号会原样露出来）；
    /// 顺带保住 `\n` —— 政策里段落之间就靠它。
    private func rich(_ s: String) -> Text {
        var opts = AttributedString.MarkdownParsingOptions()
        opts.interpretedSyntax = .inlineOnlyPreservingWhitespace
        if let a = try? AttributedString(markdown: s, options: opts) {
            return Text(a)
        }
        return Text(verbatim: s)
    }

    /// 一整段（自动去掉原串开头那个「· 」，统一由这里画点）
    private func para(_ s: String, bullet: Bool = true) -> some View {
        let body = s.hasPrefix("· ") ? String(s.dropFirst(2)) : s
        return HStack(alignment: .top, spacing: 8) {
            if bullet {
                Text(verbatim: "·")
                    .font(.callout.weight(.black))
                    .foregroundStyle(.tint)
            }
            rich(body)
                .font(bullet ? .callout : .callout)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// 带小标题的一条（相机 / 相册 / 本地网络 …）
    private func labeled(_ label: String, _ s: String) -> some View {
        let body = s.hasPrefix("· ") ? String(s.dropFirst(2)) : s
        return HStack(alignment: .top, spacing: 8) {
            Text(verbatim: "·")
                .font(.callout.weight(.black))
                .foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 3) {
                Text(label)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.primary)
                rich(body)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func section<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        card {
            Text(title)
                .font(.headline)
                .foregroundStyle(.primary)
            content()
        }
    }

    // MARK: 页面

    /// 九节正文（不含滚动容器）—— 两道用法共用这一份，别复制
    private var inner: some View {
        VStack(spacing: 16) {

                // 头卡：一句话结论 + 版本
                card {
                    Text(String(localized: "这个 App 不主动联网、不需要注册、不收集你的任何信息。你记的约稿数据只存在你自己这台手机里；唯一会碰网络的是「二维码传输」，那也只是两台手机在同一个 Wi-Fi 内直传，不出网、不经服务器。"))
                        .font(.callout.weight(.medium))
                        .fixedSize(horizontal: false, vertical: true)

                    Text(String(format: String(localized: "适用版本：iOS 版 %@（build %@）及以后"), version, build))
                        .font(.footnote)
                        .foregroundStyle(.secondary)

                    Text(String(localized: "最后更新：2026 年 12 月 4 日（第九版 —— 语言列表按 5 种逐一列出，跟实际打包一致）"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                section(String(localized: "一、我们不收集任何信息")) {
                    para(String(localized: "最能说明问题的一点：这个 App **没有服务器、没有账号**，代码里唯一会碰网络的只有「二维码传输」—— 那也只是两台手机在同一个 Wi-Fi 内直传，不出网、不经任何第三方。"))
                    para(String(localized: "你可以自己核对：App 的「设置 → 通用 → 后台 App 刷新」里没有它，「隐私与安全性 → 分析与改进」里也查不到它的上传记录。"))
                    // ⚠️ 2026-12-04 逸风核对：这里原来只写「繁體中文（香港、台灣）/ English」，
                    //    把 5 种语言含糊成了 3 段。现在按嘴里说的那样一种一种列出来 ——
                    //    也跟设置 → 语言 那段页脚（简体中文 · 繁體中文（香港 / 台灣）· English (UK / US)）对齐。
                    para(String(localized: "内置 5 套语言包（简体中文 / 繁體中文（台灣）/ 繁體中文（香港）/ English (US) / English (GB)）随安装文件一起打包，不联网下载，也不上传任何内容。"))
                    para(String(localized: "本 App 是个人做的小工具，免费分享，不盈利，不为商业目的收集任何数据。"))
                }

                section(String(localized: "二、你录入的数据存在哪")) {
                    para(String(localized: "· 约稿记录（画师、内容、总价、已付、进度、截止日、备注）和画师联系方式，都存在这台手机上 App 自己的沙盒里"))
                    para(String(localized: "· 参考图（2026-10-03 新加）：你给某条约稿配的图，也只存在这台手机里（App 自己的目录，其他 App 读不到）。选图走的是系统自带的图片选择器 —— App **不申请相册权限**，也看不到你没选的那些图。"))
                    para(String(localized: "全在这台手机的 App 私有目录里，别的 App 读不到。卸载 App 会连数据一起删掉。"))
                }

                section(String(localized: "三、数据怎么删")) {
                    para(String(localized: "全在这台手机的 App 私有目录里，别的 App 读不到。卸载 App 会连数据一起删掉。"))
                    para(String(localized: "· 想留着就自己导出备份：设置 → 备份与恢复 → 立即备份一份，文件在「文件」App → 我的 iPhone → 约稿账本"))
                    para(String(localized: "单条记录左滑就能删；批量删在列表右上角进「多选」。删掉的记录不会偷偷留在别处 —— 也没有别处。"))
                }

                section(String(localized: "四、用到的权限，各自干什么")) {
                    labeled(String(localized: "相机"), String(localized: "· 只在「二维码传输 → 新手机（扫码）」时用，扫完即走；不拍照、不存照片、不上传"))
                    labeled(String(localized: "相册（只写不读）"), String(localized: "· 把「战绩图」存进你的相册（只有「加」的权限，读不了你相册里已有的照片）"))
                    labeled(String(localized: "参考图"), String(localized: "不申请。给约稿配参考图走的是系统自带的图片选择器 —— 只有你亲手挑中的那张会交给 App。"))
                    labeled(String(localized: "本地网络"), String(localized: "· 旧手机出码、新手机扫一下 —— 只在同一个 Wi-Fi 内走，不出网、不经服务器。"))
                    para(String(localized: "关于面容 ID：人脸数据由手机的安全隔区保管，App 拿不到也存不下来，只会收到系统给的一个「通过 / 不通过」。\n关于通知：提醒是在你手机上本地生成的，不经过任何服务器。"))
                }

                section(String(localized: "五、关于 iCloud 备份（这点得说清楚）")) {
                    para(String(localized: "iPhone 一般开着「iCloud 云备份」：手机插着电、连着 Wi-Fi、锁屏的时候，系统会自动把整台手机备份到你的 iCloud 里 —— **本 App 的数据也可能被一起备份走**。"))
                    para(String(localized: "这件事由你的手机设置和你的 Apple 账号决定，App 本身不参与、也看不到。不想让它被备份：设置 → 你的名字 → iCloud → iCloud 云备份，关掉即可。"))
                }

                section(String(localized: "六、导出 / 分享备份的时候")) {
                    para(String(localized: "· 备份是你主动导出的一个 JSON 文件，存到哪、发给谁，完全由你决定"))
                    para(String(localized: "· 导出备份的时候，参考图会以文字形式（base64）一起打包进备份文件 —— 所以**备份从此会大一些**（一张图约 150–400KB，换来的是换手机、iOS 和安卓互导都不丢图）。"))
                    para(String(localized: "· **「分享备份」出去的那一份必须设密码**（至少 6 位，AES-256-GCM + PBKDF2 20 万次）：设了密码，文件里存的就是密文，只有知道密码的人才打得开。安卓版和 iOS 版用的是同一个加密格式，两边可以互解。"))
                    para(String(localized: "· **密码没有找回**：忘了就永久打不开那份文件，App 也帮不了你。密码只在你手上的那台设备里用一次就丢，不存进系统、不上传，所以别指望能查到。"))
                    para(String(localized: "· **不设密码的备份是明文的**：「立即备份一份」和 App 自动留在本机的快照都不套密码 —— 它们不出手机。这类文件里有你的约稿记录、金额、备注、画师联系方式，参考图也在里头（base64 编码）。一旦把它发给别人，就等于把这些全交出去，请自己收好。"))
                    para(String(localized: "· 加密的那份发给别人时，密码要**另外**告诉他 —— 别把密码和文件放在同一条消息里，那样等于没加密"))
                    para(String(localized: "· 一旦你把它发给别人（微信、QQ、网盘等），那份文件就不再受本 App 保护了 —— 里面含画师联系方式，请自己收好"))
                }

                section(String(localized: "七、未成年人")) {
                    para(String(localized: "本 App 不收集任何个人信息，因此也不存在「收集未成年人信息」的问题。未成年人使用建议在监护人知情的情况下进行。"))
                }

                section(String(localized: "八、政策变更")) {
                    para(String(localized: "· 如果以后功能有变化（比如加入同步、云备份等），本政策会同步更新、改掉版本号，**App 下次启动会重新让你读一遍并同意**。目前没有服务器、没有账号，也没有把数据传到网上的任何计划。"))
                }

                section(String(localized: "九、联系方式")) {
                    para(String(localized: "· 邮箱：error1100@icloud.com（在「反馈与建议」里点一下，会替你写好邮件）"))
                    para(String(localized: "· 「复制邮箱」会把地址放进剪贴板 —— 粘到微信 / QQ 发给作者本人也行\n· 或者去 GitHub 提 Issue：github.com/1100-docx/CommissionBook/issues"))
                }

                // 页脚
                Text(String(localized: "这份说明是照代码核出来的。哪一条你照着点不到，告诉我，我改。"))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 24)
                    .padding(.top, 2)
                    .padding(.bottom, 18)
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            // 折叠屏（iPhone Duo 展开）上屏很宽，长文拉成一条线很难读 —— 卡个可读宽度
            .readableWidth(AdaptiveLayout.longTextWidth)
    }

    var body: some View {
        if scrolls {
            ScrollView { inner }
                .background(pageBG)
        } else {
            inner
        }
    }
}
// >>> RENDER:END

// MARK: - 隐私政策（外壳：顶栏标题）

struct PrivacyPolicyView: View {
    private var version: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "?"
    }

    private var build: String {
        (Bundle.main.infoDictionary?["CFBundleVersion"] as? String) ?? "?"
    }

    var body: some View {
        PrivacyContent(version: version, build: build)
            .navigationTitle(String(localized: "隐私政策"))
            .navigationBarTitleDisplayMode(.inline)
    }
}
