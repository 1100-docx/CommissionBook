//
//  Lock.swift
//
//  从原版 Views*.swift 按功能拆出来的（2026-12-03 拆，逻辑一行没改）。
//

import SwiftUI
import Charts
import PhotosUI
import UniformTypeIdentifiers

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
