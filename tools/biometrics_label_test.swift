//
//  biometrics_label_test.swift
//  文案映射回归测试（2026-12-03 加）
//
//  为什么放这儿：锁屏原来写死「用 Face ID 解锁」，iPhone Duo 是指纹机就喊错话。
//  改完之后必须有人盯着「指纹机不许出现 Face ID 字样」这条 —— 就靠这个测试。
//
//  Biometrics.swift 只依赖 Foundation + LocalAuthentication，不碰 UIKit，
//  所以能直接在 macOS 上编来跑，不需要模拟器（模拟器挂的时候这条照样能验）。
//
//  跑法（在工程根目录）：
//      xcrun --sdk macosx swiftc -O Biometrics.swift tools/biometrics_label_test.swift -o /tmp/bio_test
//      /tmp/bio_test
//
//  期望：本机命中哪档不重要（Mac mini 没有生物识别 → passcode），
//        重要的是最后三行「串味检查」全为 ✅，退出码 0。
//
import Foundation

@main
struct BioTest {
    static func main() {
        let real = Biometrics.kind(refresh: true)
        print("① 本机 LAContext 判定结果：\(real)")
        print("   本机 available() = \(Biometrics.available())")
        let st = Biometrics.status(refresh: true)
        print("   诊断：kind=\(String(describing: st.kind))  LAError=\(st.errorCode)")
        print("   给用户的话：\(Biometrics.trouble ?? "（能用，不打扰）")")
        print("   反馈邮件那行：\(Biometrics.describeForSupport)")
        print()

        print("② 四档文案（这台机器实际只会命中其中一档，其余是给别的机型准备的）：")
        let all: [BiometricKind] = [.faceID, .touchID, .opticID, .passcode, .none]
        for k in all {
            let mark = (k == real) ? "  ← 本机命中" : ""
            print("   \(String(describing: k).padding(toLength: 10, withPad: " ", startingAt: 0)) 图标=\(k.symbol.padding(toLength: 8, withPad: " ", startingAt: 0)) 副标题=\(k.lockHint)  按钮=\(k.unlockTitle)  开关=\(k.protectTitle)\(mark)")
        }
        print()

        // ③ 断言：指纹机不能出现 Face ID 字样，面容机不能出现指纹字样
        let wrong1 = BiometricKind.touchID.unlockTitle.contains("Face ID")
        let wrong2 = BiometricKind.touchID.protectTitle.contains("Face ID")
        let wrong3 = BiometricKind.faceID.unlockTitle.contains("指纹") || BiometricKind.faceID.unlockTitle.contains("Touch")
        print("③ 串味检查：")
        print("   指纹机按钮里含 Face ID？  \(wrong1 ? "❌ 有" : "✅ 没有")")
        print("   指纹机开关里含 Face ID？  \(wrong2 ? "❌ 有" : "✅ 没有")")
        print("   面容机按钮里含指纹/Touch？ \(wrong3 ? "❌ 有" : "✅ 没有")")
        if wrong1 || wrong2 || wrong3 {
            print("结果：❌ 有串味")
            exit(1)
        }
        print("结果：✅ 全过")
    }
}
