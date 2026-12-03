//
//  QRTransfer.swift
//
//  从原版 Views*.swift 按功能拆出来的（2026-12-03 拆，逻辑一行没改）。
//

import SwiftUI
import Charts
import PhotosUI
import UniformTypeIdentifiers

// MARK: - 二维码传输（占位：用系统分享面板传备份文件）

struct QrShowView: View {
    let onClose: () -> Void
    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Image(systemName: "qrcode").font(.system(size: 80))
                Text(String(localized: "用「文件」App 把备份发到另一台设备，或用隔空投送。"))
                    .multilineTextAlignment(.center).foregroundStyle(.secondary)
            }
            .padding().navigationTitle(String(localized: "传数据"))
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成", action: onClose) } }
        }
    }
}

struct QrScanView: View {
    let onScanned: (Int) -> Void
    let onClose: () -> Void
    @State private var showingFiles = false
    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Image(systemName: "qrcode.viewfinder").font(.system(size: 80))
                Button(String(localized: "从文件选备份")) { showingFiles = true }
                    .buttonStyle(.borderedProminent)
                Text(String(localized: "选一份备份文件即可恢复")).font(.caption).foregroundStyle(.secondary)
            }
            .padding().navigationTitle(String(localized: "恢复数据"))
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("取消", action: onClose) } }
            .sheet(isPresented: $showingFiles) {
                BackupFilePicker { url in
                    let n = Backup.restore(from: url)
                    showingFiles = false
                    onScanned(n ?? 0)
                }
            }
        }
    }
}

struct BackupFilePicker: UIViewControllerRepresentable {
    let onPick: (URL) -> Void
    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let vc = UIDocumentPickerViewController(forOpeningContentTypes: [UTType.json, UTType.data])
        vc.delegate = context.coordinator
        return vc
    }
    func updateUIViewController(_ vc: UIDocumentPickerViewController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(onPick: onPick) }
    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onPick: (URL) -> Void
        init(onPick: @escaping (URL) -> Void) { self.onPick = onPick }
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            guard let url = urls.first else { return }
            guard url.startAccessingSecurityScopedResource() else { return }
            onPick(url)
            url.stopAccessingSecurityScopedResource()
        }
    }
}
