//
//  SaneTextField.swift
//
//  从原版 Views*.swift 按功能拆出来的（2026-12-03 拆，逻辑一行没改）。
//

import SwiftUI
import Charts
import PhotosUI
import UniformTypeIdentifiers

// MARK: - 「像微信那样」的单行输入框（2026-10-17 加）

/// 中文拼音正常 ＋ **英文首字母自动大写** —— 两个都要。
///
/// **为什么要绕回 UIKit**（2026-10-17 逸风报的第二个 bug）：
/// · 前一天为修「拼音第一个字母被当成英文字母」，在根视图上全局设了
///   `.textInputAutocapitalization(.never)`（见 `App.swift`）。
/// · 但那是 SwiftUI 的**一刀切**：`autocapitalizationType` 是**输入框自己的属性**，
///   它不区分键盘语言 ⇒ 英文键盘的「句首自动大写」也被一起砍掉了。
///   他原话：「這樣子切換到英文輸入法就不自動大写第一個字母了」。
/// · UIKit 的 `UITextField` 跟**微信 / QQ 是同一个行为**：`autocapitalizationType = .sentences`
///   在**中文拼音键盘下系统会自动忽略**（中文本来没有大小写），**英文键盘下照常开 shift**。
///   ⇒ 所以只把「既可能打中文、也可能打英文画师名」的那两个框换回来，别处不动。
///
/// ⚠️ 只用于**单行**输入。多行（备注）仍用 SwiftUI 的 `TextField(axis: .vertical)`。
struct SaneTextField: UIViewRepresentable {
    @Binding var text: String
    var placeholder: String

    func makeUIView(context: Context) -> UITextField {
        let tf = UITextField()
        tf.borderStyle = .none
        // 关键就是这一行：英文句首大写；中文键盘由系统自动忽略
        tf.autocapitalizationType = .sentences
        tf.returnKeyType = .done
        tf.font = .preferredFont(forTextStyle: .body)
        tf.adjustsFontForContentSizeCategory = true
        tf.textColor = .label
        tf.delegate = context.coordinator
        tf.addTarget(context.coordinator,
                     action: #selector(Coordinator.editingChanged(_:)),
                     for: .editingChanged)
        return tf
    }

    func updateUIView(_ tf: UITextField, context: Context) {
        // ⚠️ 只在真的不一样时回写 —— 每次写都会把光标挪到末尾，打字中途会跳
        if tf.text != text { tf.text = text }
        if tf.placeholder != placeholder { tf.placeholder = placeholder }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UITextFieldDelegate {
        private let parent: SaneTextField
        init(_ parent: SaneTextField) { self.parent = parent }

        @objc func editingChanged(_ tf: UITextField) {
            parent.text = tf.text ?? ""
        }

        func textFieldShouldReturn(_ tf: UITextField) -> Bool {
            tf.resignFirstResponder()
            return true
        }
    }
}
