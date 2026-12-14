//
//  Lock.swift
//
//  Face ID / Touch ID 锁屏（2026-12-03 按逸风的截图重画，当天晚些再改成自动认机型）。
//
//  截图里的样子：洁白底，中间一枚蓝色 faceid 线稿 + 「约稿账本已锁定」+
//  「刷脸才能看」，底部一颗蓝色胶囊「用 Face ID 解锁」。
//
//  ⚠️ 2026-12-03（第二次改）：**「Face ID」三个字不许再写死。**
//     原来图标会变（faceid / touchid），底下那行字却永远是「用 Face ID 解锁」。
//     iPhone Duo 是指纹机（本机 SDK 档案里 iPhone 家族只有它带 com.apple.touch-id），
//     装上去就是对着用户喊错话。现在图标、副标题、按钮字全部从
//     `Biometrics.kind()` 出来：刷脸 / 指纹 / 密码 / 中性四档。
//     判定逻辑和「为什么不靠机型表猜」见 Biometrics.swift 和 DeviceModel.swift。
//
//  ⚠️ 2026-12-03 晚：顶上那个黑底绿笑脸的方块**删掉了**。
//     那是 iPhone 的**灵动岛**（截图第 3 张里它中间还挂着个绿色对勾），
//     属于系统 UI，不是这个 App 画的东西 —— 我照着截图误当成了 App 记号。
//
//  ⚠️ 另一个真 bug 也顺手修了：原来那个按钮**自己也调了一遍** Biometrics.authenticate，
//     成功后又调 onFaceID() —— 而 onFaceID 挂的是 askUnlock，askUnlock 里**又**调
//     一次 authenticate。等于点一下刷两次脸。现在按钮只把请求交出去，
//     由外面那个唯一的入口去弹（它自己带 inFlight 防叠）。
//

import SwiftUI

struct LockScreen: View {
    @Environment(\.cbAccent) private var cbAccent
    let onFaceID: () -> Void

    /// 每次出现重算一次：用户可能刚去系统设置里录了指纹 / 开了面容。
    /// 平时是缓存值，不反复问 LAContext（那个调用要几毫秒，别放在 body 里跑）。
    @State private var kind: BiometricKind = Biometrics.kind()

    var body: some View {
        ZStack {
            Color(.systemBackground).ignoresSafeArea()

            VStack(spacing: 0) {
                Spacer()

                // 中间：蓝色线稿 + 两行字
                VStack(spacing: 14) {
                    Image(systemName: kind.symbol)
                        // ⚠️ 2026-12-03：逸风「Face ID 的图标调到 75 大小」（原来是 54）
                        .font(.system(size: 75, weight: .light))
                        .foregroundStyle(.tint)
                        // 指纹机 ↔ 面容机切换时图标平滑换掉，别硬跳
                        .contentTransition(.symbolEffect(.replace))

                    VStack(spacing: 6) {
                        Text(String(localized: "约稿账本已锁定"))
                            .font(.title2.bold())
                            .foregroundStyle(.primary)
                        Text(kind.lockHint)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                // 底部那颗蓝色胶囊 —— 只是把请求交出去，自己不含刷脸逻辑（见文件头注释）
                Button {
                    onFaceID()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: kind.symbol)
                            .font(.system(size: 17, weight: .semibold))
                        Text(kind.unlockTitle)
                            .font(.headline)
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background(cbAccent, in: Capsule())
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 56)
                .padding(.bottom, 64)
                // 折叠屏（iPhone Duo 展开）时屏很宽，按钮别横到一整个屏 ——
                // 卡在 560pt 居中，单手也够得着。窄屏碰不到上限，等于没加。
                .readableWidth()
            }
        }
        .onAppear { kind = Biometrics.kind(refresh: true) }
    }
}

// MARK: - 退到后台时糊住系统快照

/// 后台遮罩（2026-12-03 按逸风的截图改）。
///
/// 原来是一块 `.regularMaterial` + 一只「举手」图标，一个字都没有 ——
/// 截图里是**奶白色的糊 + 一只眼睛划掉的图标 + 「已隐藏」**。
/// 语义上也更对：这不是「禁止」，是「藏起来了」。
struct PrivacyBlur: View {
    var body: some View {
        ZStack {
            // 先拿系统底色调成奶白，再盖一层最薄的材质做磨砂 ——
            // 只用 material 的话在深色模式下会透出黑，跟截图的白不一样
            Color(.systemBackground).opacity(0.86).ignoresSafeArea()
            Rectangle().fill(.ultraThinMaterial).ignoresSafeArea()

            VStack(spacing: 12) {
                Image(systemName: "eye.slash.fill")
                    .font(.system(size: 34, weight: .regular))
                    .foregroundStyle(.secondary)
                Text(String(localized: "已隐藏"))
                    .font(.headline)
                    .foregroundStyle(.secondary)
            }
        }
        .transition(.opacity)
    }
}
