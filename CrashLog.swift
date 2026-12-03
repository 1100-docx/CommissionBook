//
//  CrashLog.swift
//
//  从原版 Views*.swift 按功能拆出来的（2026-12-03 拆，逻辑一行没改）。
//

import SwiftUI
import Charts
import PhotosUI
import UniformTypeIdentifiers

struct CrashLogView: View {
    @State private var records = CrashLog.allRecords()
    var body: some View {
        List {
            if records.isEmpty { Text(String(localized: "没有崩溃记录")).foregroundStyle(.secondary) }
            ForEach(records.indices, id: \.self) { i in
                Text(records[i]["reason"] as? String ?? "?").font(.caption)
            }
            Section { Button(String(localized: "清空全部记录"), role: .destructive) {
                CrashLog.clear(); records = []
            } }
        }
        .navigationTitle(String(localized: "崩溃记录"))
    }
}
