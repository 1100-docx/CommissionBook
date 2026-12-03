//
//  Avatar.swift
//
//  从原版 Views*.swift 按功能拆出来的（2026-12-03 拆，逻辑一行没改）。
//

import SwiftUI
import Charts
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
