//
//  Lock.swift
//
//  Face ID 锁屏（2026-12-03 按逸风的截图重画）。
//
//  原来是三行字：一把灰锁 + 「已锁定」+ 一个 borderedProminent 按钮 —— 看着像
//  系统弹出来的临时视图，不像这个 App 自己的门。
//
//  截图里的样子：
//    · 洁白底，最上面一枚黑底霓虹绿的笑脸方块（App 的记号），带柔和投影
//    · 大留白
//    · 中间蓝色 faceid 线稿 + 「约稿账本已锁定」+「刷脸才能看」
//    · 底部一颗蓝色胶囊「用 Face ID 解锁」，左边带白色 faceid 小图标
//
//  ⚠️ 顺手修掉一个真 bug：原来那个按钮**自己也调了一遍** Biometrics.authenticate，
//     成功后又调 onFaceID() —— 而 onFaceID 挂的是 askUnlock，askUnlock 里**又**调
//     一次 authenticate。等于点一下刷两次脸。现在按钮只把请求交出去，
//     由外面那个唯一的入口去弹（它自己带 inFlight 防叠）。
//

import SwiftUI

struct LockScreen: View {
    let onFaceID: () -> Void

    var body: some View {
        ZStack {
            Color(.systemBackground).ignoresSafeArea()

            VStack(spacing: 0) {
                // 顶部那枚 App 记号 —— 黑底 + 霓虹绿笑脸，带一层散开的投影
                NeonFaceMark()
                    .frame(width: 104, height: 104)
                    .shadow(color: .black.opacity(0.18), radius: 22, x: 0, y: 12)
                    .padding(.top, 56)

                Spacer(minLength: 40)

                // 中间：蓝色线稿 + 两行字
                VStack(spacing: 14) {
                    Image(systemName: "faceid")
                        .font(.system(size: 54, weight: .light))
                        .foregroundStyle(.tint)

                    VStack(spacing: 6) {
                        Text(String(localized: "约稿账本已锁定"))
                            .font(.title2.bold())
                            .foregroundStyle(.primary)
                        Text(String(localized: "刷脸才能看"))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer(minLength: 40)

                // 底部那颗蓝色胶囊 —— 只是把请求交出去，自己不含刷脸逻辑（见文件头注释）
                Button {
                    onFaceID()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: Biometrics.symbol)
                            .font(.system(size: 17, weight: .semibold))
                        Text(String(localized: "用 Face ID 解锁"))
                            .font(.headline)
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background(Color.accentColor, in: Capsule())
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 56)
                .padding(.bottom, 64)
            }
        }
    }
}

// MARK: - 顶部那枚记号（黑底 + 霓虹绿笑脸）

/// 照截图画的：黑圆角方块里一枚发光的绿笑脸 —— 两只眼睛、一条上扬的嘴、
/// 四角各一段取景框的折线。纯 SwiftUI 现画，不依赖图片资源（换图标以后
/// 这枚记号也不用跟着变）。
struct NeonFaceMark: View {
    private let neon = Color(red: 0.42, green: 1.0, blue: 0.30)

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(.black)

            GeometryReader { geo in
                let w = geo.size.width
                let h = geo.size.height
                let t = max(1.6, w * 0.030)        // 线宽

                ZStack {
                    // 四角取景框折线
                    ForEach(0..<4, id: \.self) { corner in
                        CornerBracket()
                            .stroke(neon.opacity(0.92),
                                    style: StrokeStyle(lineWidth: t, lineCap: .round))
                            .frame(width: w * 0.20, height: h * 0.20)
                            .rotationEffect(.degrees(Double(corner) * 90))
                            .position(x: corner == 0 || corner == 3 ? w * 0.245 : w * 0.755,
                                      y: corner < 2 ? h * 0.245 : h * 0.755)
                    }

                    // 两只眼睛
                    HStack(spacing: w * 0.155) {
                        Circle().fill(neon).frame(width: t * 1.9, height: t * 1.9)
                        Circle().fill(neon).frame(width: t * 1.9, height: t * 1.9)
                    }
                    .position(x: w * 0.5, y: h * 0.435)

                    // 嘴：一段上扬的弧
                    SmileArc()
                        .stroke(neon, style: StrokeStyle(lineWidth: t, lineCap: .round))
                        .frame(width: w * 0.26, height: h * 0.14)
                        .position(x: w * 0.5, y: h * 0.615)
                }
            }
            // 霓虹感：自己先发一层光
            .shadow(color: neon.opacity(0.75), radius: 7)
            .shadow(color: neon.opacity(0.35), radius: 16)
        }
    }
}

/// 一个左上角的取景框折线（另外三个角靠 rotate 转出来）
private struct CornerBracket: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.minY + rect.width * 0.18))
        p.addQuadCurve(to: CGPoint(x: rect.minX + rect.width * 0.18, y: rect.minY),
                       control: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        return p
    }
}

/// 嘴（向上的二次曲线）
private struct SmileArc: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY),
                       control: CGPoint(x: rect.midX, y: rect.maxY * 1.9))
        return p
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
