//
//  PrivacyGate.swift
//  开屏那道隐私门 —— 第一次打开 App，必须先把隐私政策读到最底下，
//  右上角那颗 ✓ 才会从灰变蓝、才点得动。
//
//  ⚠️ 2026-12-03 加（逸风：「应用开屏应该要求用户阅读隐私政策，弹出一个全屏 Sheet，
//     用户阅读到底右上角的灰色对勾按钮才能变成蓝色并可以点击关闭」）。
//
//  为什么不做成「点一下就同意」：这个 App 说过「不收集任何信息」，
//  那就得让人**真的有机会读到**这句话，而不是闭眼打个勾。
//
//  三个细节：
//    ① 用 `fullScreenCover` —— 全屏、且**不能下滑关掉**，只能走右上角那颗 ✓
//    ② 「读到底」靠滚动位置判断（marker + PreferenceKey），到过一次就一直算读过了，
//       不会因为你往回滑一点又把按钮变灰
//    ③ 政策版本变了（`PrivacyPolicy.version`）会**重新要求读一遍** —— 这也是政策
//       第八节里写给用户的承诺，两边必须一致
//

import SwiftUI

// MARK: - 政策版本 / 同意记录

enum PrivacyPolicy {
    /// 政策版本。改一次隐私政策就改这里 —— 用户下次开 App 会被要求重读一遍。
    /// ⚠️ 必须跟 `Privacy.swift` 里那句「最后更新：…（第九版）」对得上，别只改一头。
    /// 2026-12-04 v8：分享备份加了密码（政策第六节改了三段）。
    /// 2026-12-04 v9：第一节的语言列表从「3 段」改成按 5 种逐一列出（跟实际打包对齐）。
    /// 版本一变，已经读过老版本的手机下次开 App 会被**重新要求读到底**——这是刻意做的，别嫌烦。
    static let version = "2026-12-04-v9"

    private static let agreedKey = "privacyAgreedVersion"

    /// 当前版本读过了没有
    static var agreed: Bool {
        UserDefaults.standard.string(forKey: agreedKey) == version
    }

    static func markAgreed() {
        UserDefaults.standard.set(version, forKey: agreedKey)
    }

    /// 调试用：清掉同意记录，下次开 App 会重新弹
    static func reset() {
        UserDefaults.standard.removeObject(forKey: agreedKey)
    }
}

// MARK: - 滚到底的探测

private struct ScrollBottomKey: PreferenceKey {
    static var defaultValue: CGFloat = .greatestFiniteMagnitude
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = min(value, nextValue())
    }
}

// MARK: - 隐私门

struct PrivacyGateView: View {
    @Environment(\.cbAccent) private var cbAccent
    /// 读完并点了 ✓
    let onAgree: () -> Void

    /// 读到过最底下了没有（到过一次就锁住，往回滑不会变回去）
    @State private var reachedBottom = false

    private var version: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "?"
    }

    private var build: String {
        (Bundle.main.infoDictionary?["CFBundleVersion"] as? String) ?? "?"
    }

    var body: some View {
        NavigationStack {
            GeometryReader { outer in
                ScrollView {
                    VStack(spacing: 0) {
                        // 正文就是设置里那份，一个字都不另写
                        PrivacyContent(version: version, build: build, scrolls: false)

                        // 底部的「我看到了这里」标记 —— 靠它的纵坐标判断有没有滚到底
                        Color.clear
                            .frame(height: 1)
                            .background(
                                GeometryReader { g in
                                    Color.clear.preference(
                                        key: ScrollBottomKey.self,
                                        value: g.frame(in: .named("privacyGateScroll")).maxY
                                    )
                                }
                            )
                    }
                }
                .coordinateSpace(name: "privacyGateScroll")
                .onPreferenceChange(ScrollBottomKey.self) { maxY in
                    guard !reachedBottom else { return }
                    // 留 20pt 宽容：差一点点没滑到底也算读过了（手指停不精确）
                    if maxY <= outer.size.height + 20 {
                        reachedBottom = true
                    }
                }
            }
            .background(Color(.systemGroupedBackground))
            .safeAreaInset(edge: .bottom) { hintBar }
            .navigationTitle(String(localized: "隐私政策"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    // 灰色 = 还没读完，点不动；蓝色 = 读完了，点一下关掉这扇门
                    Button(action: onAgree) {
                        Image(systemName: "checkmark")
                            .font(.body.weight(.semibold))
                    }
                    .disabled(!reachedBottom)
                    .foregroundStyle(reachedBottom ? cbAccent : Color.secondary.opacity(0.45))
                    .accessibilityLabel(String(localized: "我读完了，同意并进入"))
                }
            }
            // 全屏盖着的时候**不许下滑关掉**，只能走那颗 ✓
            .interactiveDismissDisabled(true)
        }
    }

    /// 底下那行提示：没读完是灰的「继续往下滑」，读完了变成蓝的「点 ✓ 进入」
    private var hintBar: some View {
        HStack(spacing: 8) {
            if reachedBottom {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.tint)
                Text(String(localized: "看完了，点右上角的 ✓ 进入"))
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.tint)
            } else {
                Image(systemName: "chevron.down")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
                Text(String(localized: "还没划到底 —— 继续往下滑"))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 11)
        .background(.bar)
        .animation(.easeInOut(duration: 0.2), value: reachedBottom)
    }
}
