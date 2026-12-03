//
//  Help.swift  ·  帮助（怎么用 · 功能一览）/ 隐私政策 / 反馈
//
//  口径照设置页那一行的副标题：「每条两句话：干啥用、从哪儿进」。
//  每条 = 标题 + 一句说明 + 一行蓝色「📍 从哪儿进」，照 3.9.48 那个「怎么用」弹层的样式。
//
//  ⚠️ 写进来的入口路径都是照代码核过的（Ledger / Stats / Settings 里的真实按钮），
//     别凭印象加；加功能时顺手在这里补一条，不然用户会「有这功能却找不到」。
//

import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

// MARK: - 数据结构

struct HelpEntry: Identifiable {
    let id: String
    let title: String
    let desc: String
    let path: String
}

struct HelpGroup: Identifiable {
    let id: String
    let title: String
    let entries: [HelpEntry]
}

enum HelpBook {

    static func groups(_ mode: AppMode) -> [HelpGroup] {
        [
            HelpGroup(id: "basic", title: String(localized: "记一笔"), entries: [
                HelpEntry(id: "add",
                          title: String(localized: "加一条"),
                          desc: String(localized: "记一单：\(mode.other)、内容、总价、已付、进度、截止日、备注。"),
                          path: String(localized: "账本页右上角的「＋」")),
                HelpEntry(id: "edit",
                          title: String(localized: "改一条"),
                          desc: String(localized: "点开就能改，保存即生效；老数据一个字段都没动。"),
                          path: String(localized: "点那张卡片任意位置")),
                HelpEntry(id: "archive",
                          title: String(localized: "归档"),
                          desc: String(localized: "翻篇的单子收起来，归档的「不算进合计」；滑到底会自动归档。"),
                          path: String(localized: "向右滑卡片 → 紫色的「归档」")),
                HelpEntry(id: "stage",
                          title: String(localized: "推进 / 退回进度"),
                          desc: String(localized: "四档进度：待报价 → 已付定金 → 绘制中 → 已交付。推错了能原路退回来。推到「已交付」会有一个小庆祝。"),
                          path: String(localized: "向左滑卡片 → 蓝色「下一档」/ 灰色「退回」")),
                HelpEntry(id: "delete",
                          title: String(localized: "删除"),
                          desc: String(localized: "删掉就真没了，动手前会再问一句。只是不想看见它的话，用归档就行。"),
                          path: String(localized: "向左滑卡片 → 红色的「删除」")),
                HelpEntry(id: "find",
                          title: String(localized: "找一条"),
                          desc: String(localized: "按名字、内容、备注搜；上面那排胶囊按进度筛，左边那颗箭头的按钮换排序。"),
                          path: String(localized: "账本页顶上的搜索框 · 筛选胶囊 · 左上排序按钮")),
                HelpEntry(id: "multi",
                          title: String(localized: "一次处理多条"),
                          desc: String(localized: "选中多条一起归档、一起删掉，不用一条条去滑。删之前会再问一句。"),
                          path: String(localized: "账本页左上的「清单」图标 → 点卡片打勾 → 底下浮出那排")),
                HelpEntry(id: "demo",
                          title: String(localized: "开头那两条示例"),
                          desc: String(localized: "第一次打开自带的两条假数据（名字写着「示例 ·」）。想留着当参考就留着，不想要点一下就清干净。"),
                          path: String(localized: "账本页顶上那条「这 2 条是示例 · 点这里清掉」")),
            ]),

            HelpGroup(id: "money", title: String(localized: "钱和进度"), entries: [
                HelpEntry(id: "total",
                          title: String(localized: "进行中合计"),
                          desc: String(localized: "只算「进行中」的单子；归档的不进合计，但账还记着。"),
                          path: String(localized: "账本页标题下面那张「进行中合计」卡片")),
                HelpEntry(id: "unpaid",
                          title: String(localized: "未结清单"),
                          desc: String(localized: "谁的钱还欠着、哪一单、什么时候该结，一条条列出来；顶上还有合计，能一键复制成纯文字发出去。"),
                          path: String(localized: "统计页靠上的「未结清单」")),
                HelpEntry(id: "year",
                          title: String(localized: "年度报告"),
                          desc: String(localized: "一年的画报：今年一共多少、已交付几单、平均每单、最常合作的人、单笔最大、最忙的月份、未付多少。能存成图片发出去；顶上能翻上一年 / 下一年。"),
                          path: String(localized: "统计页 → 「看年度报告」")),
                HelpEntry(id: "quote",
                          title: String(localized: "报价计算器"),
                          desc: String(localized: "算个价，复制一段报给客户。加价项（加急 / 商用 / 买断…）能自己加、改、删。"),
                          path: String(localized: "设置 → 小工具 → 报价计算器（只在画师模式下出现）")),
            ]),

            HelpGroup(id: "nudge", title: String(localized: "催人、给图"), entries: [
                HelpEntry(id: "script",
                          title: String(localized: "催稿话术"),
                          desc: String(localized: "三档语气（客气 / 正常 / 直接），挑一段复制就走，全在手机上拼，不联网。"),
                          path: String(localized: "向右滑卡片 → 橙色的「催…话术」")),
                HelpEntry(id: "share",
                          title: String(localized: "分享这一单"),
                          desc: String(localized: "把这一单排成一张卡（谁、内容、多少钱、走到哪一步），图片在手机上生成，直接发出去或存下来。"),
                          path: String(localized: "向右滑卡片 → 「分享」")),
                HelpEntry(id: "photo",
                          title: String(localized: "参考图"),
                          desc: String(localized: "每单最多 6 张，可以给每张写一句备注；图存在 App 自己的文件夹里，不在相册。"),
                          path: String(localized: "编辑那一单 → 「参考图」→ 添加")),
                HelpEntry(id: "wm",
                          title: String(localized: "参考图水印"),
                          desc: String(localized: "每单一套：开关、文字、颜色、不透明度都自己定，看图和分享出去都带着。"),
                          path: String(localized: "编辑那一单 → 参考图 → 水印")),
                HelpEntry(id: "viewer",
                          title: String(localized: "看大图"),
                          desc: String(localized: "点缩略图就是大图，能左右翻、能分享原图。"),
                          path: String(localized: "编辑那一单 / \(mode.other)页 → 点任意一张参考图")),
            ]),

            HelpGroup(id: "pages", title: String(localized: "\(mode.other)和统计"), entries: [
                HelpEntry(id: "artist",
                          title: String(localized: "\(mode.other)页"),
                          desc: String(localized: "按分类分段，段头点一下能收起；一行里是约过几次、最近一次、一共多少钱。点进去能写联系方式、改分类。"),
                          path: String(localized: "底部第二个标签；左上角那颗箭头换排序")),
                HelpEntry(id: "avatar",
                          title: String(localized: "换头像"),
                          desc: String(localized: "给\(mode.other)设一张头像。挂在名字上，这个人的每一条都跟着用；换手机时头像也跟着备份走。"),
                          path: String(localized: "\(mode.other)页 → 点进某个人 → 最上面那格「头像」")),
                HelpEntry(id: "category",
                          title: String(localized: "\(mode.other)分类"),
                          desc: String(localized: "给\(mode.other)分组。内置那两档只能改名、不能删——它们是「没标过」和「分类被删了」的落点。"),
                          path: String(localized: "设置 → 分类；给某一单标档在编辑页的名字下面")),
                HelpEntry(id: "stats",
                          title: String(localized: "统计页"),
                          desc: String(localized: "本月 / 本年多少、进度分布、近 6 个月柱状图、花得最多的人。"),
                          path: String(localized: "底部第三个标签")),
            ]),

            HelpGroup(id: "data", title: String(localized: "数据"), entries: [
                HelpEntry(id: "backup",
                          title: String(localized: "立即备份一份"),
                          desc: String(localized: "生成一份 JSON 存在 App 自己的文件夹里，安卓版也能读 —— 两端数据完全互通。"),
                          path: String(localized: "设置 → 备份与恢复 → 立即备份一份")),
                HelpEntry(id: "sharebackup",
                          title: String(localized: "分享备份"),
                          desc: String(localized: "把备份发给自己（微信 / 邮件 / 隔空投送都行），换个手机就不怕丢。"),
                          path: String(localized: "设置 → 备份与恢复 → 分享备份")),
                HelpEntry(id: "restore",
                          title: String(localized: "从备份恢复"),
                          desc: String(localized: "会列出一份候选单让你自己挑，标橙色的是空备份（0 条），别选它。"),
                          path: String(localized: "设置 → 备份与恢复 → 从「我的 iPhone」文件夹恢复")),
                HelpEntry(id: "auto",
                          title: String(localized: "自动备份（每周）"),
                          desc: String(localized: "开着的话每周自动存一份，忘了备份也不会全丢。"),
                          path: String(localized: "设置 → 备份与恢复 → 自动备份")),
                HelpEntry(id: "qr",
                          title: String(localized: "二维码传输"),
                          desc: String(localized: "没有电脑也能换机：旧手机出个码，新手机在同一个 Wi-Fi 下扫一下就把备份拉过去。码 5 分钟有效、只能扫一次。"),
                          path: String(localized: "设置 → 备份与恢复 → 二维码传输")),
            ]),

            HelpGroup(id: "safety", title: String(localized: "保护和提醒"), entries: [
                HelpEntry(id: "faceid",
                          title: String(localized: "用 Face ID 保护"),
                          desc: String(localized: "每次进 App 先验一下脸（指纹机就是指纹），别人拿到手机也看不到内容。"),
                          path: String(localized: "设置 → 隐私 → 用 Face ID 保护")),
                HelpEntry(id: "blur",
                          title: String(localized: "切到后台时模糊"),
                          desc: String(localized: "切出去的一瞬间内容糊掉，多任务界面里不会露出账本。"),
                          path: String(localized: "设置 → 隐私 → 切到后台时模糊")),
                HelpEntry(id: "remind",
                          title: String(localized: "截止日提醒"),
                          desc: String(localized: "到期前 3 天、1 天各提醒一次，时间能自己定，默认关闭。通知里不出现名字、内容、金额。"),
                          path: String(localized: "设置 → 提醒 → 截止日前提醒我")),
                HelpEntry(id: "haptic",
                          title: String(localized: "震动强度"),
                          desc: String(localized: "关 / 轻 / 中 / 重四档，滑卡片、点按钮时手上有反馈。"),
                          path: String(localized: "设置 → 触感")),
                HelpEntry(id: "icon",
                          title: String(localized: "换个图标"),
                          desc: String(localized: "四套配色随便挑，桌面图标跟着换；系统会弹一句「你已更改图标」，那是 iOS 的提示，点掉就行。"),
                          path: String(localized: "设置 → 换个图标")),
                HelpEntry(id: "appearance",
                          title: String(localized: "外观"),
                          desc: String(localized: "浅色 / 深色 / 跟随系统，自己定。"),
                          path: String(localized: "设置 → 外观")),
                HelpEntry(id: "lang",
                          title: String(localized: "语言"),
                          desc: String(localized: "简中 / 繁中 / 英文等，跟着系统走 —— App 自己不改语言，改系统的就会跟着变。"),
                          path: String(localized: "设置 → 语言 → 去系统设置改")),
                HelpEntry(id: "phrase",
                          title: String(localized: "常用语"),
                          desc: String(localized: "自己攒几句常说的话，写备注时能一键插进去，是追加不是覆盖。"),
                          path: String(localized: "设置 → 常用语")),
            ]),

            HelpGroup(id: "other", title: String(localized: "其他"), entries: [
                HelpEntry(id: "feedback",
                          title: String(localized: "反馈与建议"),
                          desc: String(localized: "App 不联网，所以反馈是把内容复制下来、你自己贴到 GitHub Issue 给我。"),
                          path: String(localized: "设置 → 关于 → 反馈与建议")),
                HelpEntry(id: "privacy",
                          title: String(localized: "隐私政策"),
                          desc: String(localized: "这个 App 到底拿了你哪些数据 —— 答案是什么都不拿，全程不联网。"),
                          path: String(localized: "设置 → 关于 → 隐私政策")),
                HelpEntry(id: "crash",
                          title: String(localized: "崩溃记录"),
                          desc: String(localized: "万一闪退了，这里能看到当时发生了什么，方便告诉我是哪儿坏的。"),
                          path: String(localized: "设置 → 关于 → 崩溃记录")),
                HelpEntry(id: "egg",
                          title: String(localized: "彩蛋"),
                          desc: String(localized: "设置 → 关于里那个版本号，连着点七下。"),
                          path: String(localized: "设置 → 关于 → 版本（连点七下）")),
            ]),
        ]
    }
}

// MARK: - 帮助页

struct HelpView: View {
    let mode: AppMode

    var body: some View {
        List {
            Section {
                Text(String(localized: "记录约稿：谁、多少钱、做到哪一步、什么时候交付。数据只存在你的手机上，不联网。"))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            ForEach(HelpBook.groups(mode)) { group in
                Section(group.title) {
                    ForEach(group.entries) { e in
                        entryRow(e)
                    }
                }
            }

            Section {
                NavigationLink(String(localized: "隐私政策")) { PrivacyPolicyView() }
            } header: {
                Text(String(localized: "同样在设置里能翻到"))
            } footer: {
                Text(String(localized: "这份说明是照代码核出来的。哪一条你照着点不到，告诉我，我改。"))
            }
        }
        .navigationTitle(String(localized: "怎么用"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func entryRow(_ e: HelpEntry) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(e.title)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.primary)

            Text(e.desc)
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(alignment: .top, spacing: 5) {
                Image(systemName: "mappin.and.ellipse")
                    .font(.system(size: 12, weight: .semibold))
                Text(e.path)
                    .font(.system(size: 13, weight: .medium))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(Color.accentColor)
            .padding(.top, 1)
        }
        .padding(.vertical, 3)
    }
}

// MARK: - 隐私政策

struct PrivacyPolicyView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(String(localized: "隐私政策")).font(.title2.bold())
                Text(String(localized: "本 App 是个人做的小工具，免费分享，不盈利，不为商业目的收集任何数据。"))
                Text(String(localized: "你的约稿记录、画师备注、参考图只存在这台设备上，不会上传到任何服务器。"))
                Text(String(localized: "备份文件由你自己导出、自己保存；如果设置了密码，备份会用 AES-256-GCM 加密。"))
                Text(String(localized: "App 不使用任何统计或广告 SDK，不申请通讯录、定位等无关权限。"))
            }
            .padding()
        }
        .navigationTitle(String(localized: "隐私政策"))
    }
}

// MARK: - 反馈

struct FeedbackView: View {
    @State private var text = ""
    @State private var sent = false

    var body: some View {
        List {
            Section {
                TextEditor(text: $text).frame(minHeight: 120)
                Button(String(localized: "复制反馈内容")) {
                    UIPasteboard.general.string = text
                    sent = true
                }
                if sent {
                    Text(String(localized: "已复制，可以贴到 GitHub Issue 发给我"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } footer: {
                Text("github.com/1100-docx/CommissionBook/issues")
            }
        }
        .navigationTitle(String(localized: "反馈"))
    }
}
