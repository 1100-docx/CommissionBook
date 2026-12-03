//
//  Photo.swift
//
//  从原版 Views*.swift 按功能拆出来的（2026-12-03 拆，逻辑一行没改）。
//

import SwiftUI
import Charts
import PhotosUI
import UniformTypeIdentifiers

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
