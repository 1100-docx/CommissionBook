//
//  Haptics.swift  ·  触感
//
//  照安卓：四档（关 / 轻 / 中 / 重），设置里可调；「动了就不算点击」这类判断由手势层负责。
//

import Foundation
#if os(iOS)
import UIKit
#endif

enum Haptics {
    /// 0 = 关，1 = 轻，2 = 中，3 = 重
    static var level: Int {
        get { UserDefaults.standard.object(forKey: Self.key) as? Int ?? 1 }
        set { UserDefaults.standard.set(newValue, forKey: Self.key) }
    }

    static let key = "cb.haptics.level"

    /// 轻碰一下：点按钮、推进一格
    static func tick() {
        #if os(iOS)
        guard level > 0 else { return }
        let style: UIImpactFeedbackGenerator.FeedbackStyle =
            level == 1 ? .light : (level == 2 ? .medium : .heavy)
        UIImpactFeedbackGenerator(style: style).impactOccurred()
        #endif
    }

    /// 做成一件事：归档、交付
    static func success() {
        #if os(iOS)
        guard level > 0 else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        #endif
    }

    /// 危险动作：删除
    static func warning() {
        #if os(iOS)
        guard level > 0 else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
        #endif
    }
}
