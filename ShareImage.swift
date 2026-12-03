//
//  ShareImage.swift
//
//  从原版 Views*.swift 按功能拆出来的（2026-12-03 拆，逻辑一行没改）。
//

import SwiftUI
import Charts
import PhotosUI
import UniformTypeIdentifiers

// MARK: - 分享图

enum ShareImage {
    @MainActor
    static func saveToAlbum(items: [Commission], mode: AppMode) async -> String? {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 750, height: 1000))
        let img = renderer.image { ctx in
            UIColor.systemBackground.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 750, height: 1000))
            let total = items.reduce(0) { $0 + $1.total }
            NSString(string: mode.periodTitle).draw(at: CGPoint(x: 60, y: 80),
                withAttributes: [.font: UIFont.boldSystemFont(ofSize: 32), .foregroundColor: UIColor.label])
            NSString(string: cbMoney(total)).draw(at: CGPoint(x: 60, y: 160),
                withAttributes: [.font: UIFont.boldSystemFont(ofSize: 72), .foregroundColor: UIColor.label])
            NSString(string: "筱樾 · 约稿账本").draw(at: CGPoint(x: 60, y: 920),
                withAttributes: [.font: UIFont.systemFont(ofSize: 22), .foregroundColor: UIColor.secondaryLabel])
        }
        guard UIImageWriteToSavedPhotosAlbum(img, nil, nil, nil) != nil else { return nil }
        return nil
    }
}
