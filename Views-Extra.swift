import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

// MARK: - 头像圆

struct AvatarCircle: View {
    let name: String
    let size: CGFloat
    private let palette: [Color] = [.blue, .purple, .pink, .orange, .green, .teal, .indigo, .brown]

    var body: some View {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let ch = trimmed.first.map { String($0) } ?? "?"
        let idx = trimmed.unicodeScalars.reduce(0) { $0 + Int($1.value) } % palette.count
        ZStack {
            Circle().fill(palette[idx].opacity(0.25))
            Text(ch).font(.system(size: size * 0.45, weight: .semibold))
                .foregroundStyle(palette[idx])
        }
        .frame(width: size, height: size)
    }
}

// MARK: - 参考图横条

struct PhotoStripView: View {
    @Binding var photos: [PhotoItem]
    let onTap: (Int) -> Void
    @State private var pickerItems: [PhotosPickerItem] = []

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(photos.indices, id: \.self) { i in
                    Button {
                        onTap(i)
                    } label: {
                        if let img = PhotoStore.load(name: photos[i].name) {
                            Image(uiImage: img).resizable().scaledToFill()
                                .frame(width: 68, height: 68).clipped()
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        } else {
                            RoundedRectangle(cornerRadius: 8).fill(Color.gray.opacity(0.15))
                                .frame(width: 68, height: 68)
                                .overlay(Image(systemName: "photo"))
                        }
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button(role: .destructive) { photos.remove(at: i) } label: {
                            Label(String(localized: "删除这张"), systemImage: "trash")
                        }
                    }
                }
                if photos.count < PhotoStore.maxCount {
                    PhotosPicker(selection: $pickerItems, maxSelectionCount: PhotoStore.maxCount - photos.count,
                                 matching: .images) {
                        VStack {
                            Image(systemName: "plus")
                            Text(String(localized: "加图")).font(.caption2)
                        }
                        .frame(width: 68, height: 68)
                        .background(Color.gray.opacity(0.1))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                    .onChange(of: pickerItems) { _, new in
                        Task {
                            for item in new {
                                if let data = try? await item.loadTransferable(type: Data.self),
                                   let img = UIImage(data: data),
                                   let saved = PhotoStore.save(image: img),
                                   photos.count < PhotoStore.maxCount {
                                    photos.append(saved)
                                }
                            }
                            pickerItems = []
                        }
                    }
                }
            }
            .padding(.vertical, 2)
        }
    }
}

// MARK: - 看大图

struct PhotoViewerView: View {
    @Binding var photos: [PhotoItem]
    let startIndex: Int
    let watermark: WatermarkStyle?
    @State private var index: Int
    @Environment(\.dismiss) private var dismiss

    init(photos: Binding<[PhotoItem]>, startIndex: Int, watermark: WatermarkStyle?) {
        self._photos = photos
        self.startIndex = startIndex
        self.watermark = watermark
        self._index = State(initialValue: startIndex)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                if photos.indices.contains(index), let img = PhotoStore.load(name: photos[index].name) {
                    Image(uiImage: img).resizable().scaledToFit()
                        .overlay { if let w = watermark { WatermarkOverlay(style: w) } }
                }
            }
            .navigationTitle("\(index + 1) / \(photos.count)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
                ToolbarItem(placement: .bottomBar) {
                    HStack {
                        Button { if index > 0 { index -= 1 } } label: { Image(systemName: "chevron.left") }
                            .disabled(index <= 0)
                        Spacer()
                        Button { if index < photos.count - 1 { index += 1 } } label: { Image(systemName: "chevron.right") }
                            .disabled(index >= photos.count - 1)
                    }
                }
            }
        }
    }
}

/// 斜排平铺水印（跟分享图同一个画法）
struct WatermarkOverlay: View {
    let style: WatermarkStyle
    var body: some View {
        VStack(spacing: 40) {
            ForEach(0..<5, id: \.self) { _ in
                HStack(spacing: 30) {
                    ForEach(0..<3, id: \.self) { _ in
                        Text(style.text)
                            .font(.caption)
                            .foregroundStyle(Watermark.color(style.colorArgb).opacity(style.percent / 100))
                            .rotationEffect(.degrees(-25))
                    }
                }
            }
        }
        .allowsHitTesting(false)
    }
}

struct WatermarkPreviewCard: View {
    let text: String
    let colorArgb: Int
    let percent: Double
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8).fill(Color.gray.opacity(0.15))
                .frame(height: 90)
            if !text.isEmpty {
                WatermarkOverlay(style: WatermarkStyle(text: text, colorArgb: colorArgb, percent: percent))
            }
        }
    }
}

// MARK: - 小弹层

struct CelebrateOverlay: View {
    let label: String
    let done: () -> Void
    @State private var scale: CGFloat = 0.8
    var body: some View {
        ZStack {
            Color.black.opacity(0.25).ignoresSafeArea().onTapGesture(perform: done)
            VStack(spacing: 12) {
                Image(systemName: "checkmark.circle.fill").font(.system(size: 48)).foregroundStyle(.green)
                Text(label).font(.headline)
            }
            .padding(28).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
            .scaleEffect(scale).onAppear { withAnimation(.spring) { scale = 1 } }
        }
    }
}

struct ConfirmPopup: View {
    let title: String
    let message: String
    let confirm: () -> Void
    let cancel: () -> Void
    var body: some View {
        ZStack {
            Color.black.opacity(0.3).ignoresSafeArea().onTapGesture(perform: cancel)
            VStack(spacing: 16) {
                Text(title).font(.headline)
                Text(message).font(.subheadline).foregroundStyle(.secondary)
                HStack {
                    Button(String(localized: "取消"), action: cancel).buttonStyle(.bordered)
                    Button(String(localized: "确定"), role: .destructive, action: confirm).buttonStyle(.borderedProminent)
                }
            }
            .padding(24).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        }
    }
}

/// 合计金额的滚动数字（重建版）。数值变化时旧数字滑出、新数字滑入。
struct RollingMoney: View {
    let value: Double
    var fontSize: CGFloat = 20
    var color: Color = .primary

    @State private var displayed: Double = 0

    var body: some View {
        Text(cbMoney(displayed))
            .font(.system(size: fontSize, weight: .semibold, design: .rounded))
            .foregroundStyle(color)
            .monospacedDigit()
            .id(displayed)
            .transition(.move(edge: .top).combined(with: .opacity))
            .onAppear { displayed = value }
            .onChange(of: value) { _, newValue in
                withAnimation(.easeOut(duration: 0.3)) { displayed = newValue }
            }
            .accessibilityLabel("合计金额")
    }
}


// MARK: - 补齐：原始 Views.swift 引用的辅助符号

/// 7 天内 ≥3 单的那句提醒
struct CrowdNote: View {
    let count: Int
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "flame.fill").foregroundStyle(.orange)
            Text(String(localized: "最近 7 天有 \(count) 单，忙不过来记得歇歇～"))
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}

/// 右滑那颗橙色按钮的标题（跟着模式走）
enum Nudge {
    static func title(_ mode: AppMode) -> String {
        mode == .buyer
            ? String(localized: "催交稿话术")
            : String(localized: "催尾款话术")
    }
}

/// 待结清单：未付/未收金额大于 0 的条目
func unpaidList(_ items: [Commission]) -> [Commission] {
    items.filter { $0.unpaid > 0 }
}

/// 金额转纯数字串（编辑表单回填用，整数不带小数点）
func cbMoneyNum(_ v: Double) -> String {
    if v.truncatingRemainder(dividingBy: 1) == 0 {
        return String(format: "%.0f", v)
    }
    return String(format: "%.2f", v)
}

/// 金额输入净化：只留数字和一个小数点，最多两位小数
func cbSanitizeMoney(_ s: String) -> String {
    var out = ""
    var dot = false
    var decimals = 0
    for ch in s {
        if ch == "." || ch == "。" {
            if !dot { out.append("."); dot = true }
        } else if ch.isNumber {
            out.append(ch)
            if dot { decimals += 1; if decimals >= 2 { break } }
        }
    }
    return out
}

/// 锁屏时糊住内容的那层（Face ID 解锁入口由 Passcode 处理）
struct LockScreen: View {
    let onFaceID: () -> Void
    var body: some View {
        ZStack {
            Color(.systemBackground).ignoresSafeArea()
            VStack(spacing: 16) {
                Image(systemName: "lock.fill").font(.largeTitle).foregroundStyle(.secondary)
                Text(String(localized: "已锁定")).font(.headline)
                Button {
                    Biometrics.authenticate(reason: String(localized: "解锁约稿账本")) { ok in
                        if ok { onFaceID() }
                    }
                } label: {
                    Label(String(localized: "用 Face ID 解锁"), systemImage: "faceid")
                        .buttonStyle(.borderedProminent)
                }
            }
        }
    }
}

/// 退到后台时糊住系统快照的毛玻璃
struct PrivacyBlur: View {
    var body: some View {
        ZStack {
            Rectangle().fill(.regularMaterial).ignoresSafeArea()
            Image(systemName: "hand.raised.fill")
                .font(.largeTitle).foregroundStyle(.secondary)
        }
    }
}
