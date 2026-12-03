//
//  Phrases.swift
//
//  从原版 Views*.swift 按功能拆出来的（2026-12-03 拆，逻辑一行没改）。
//

import SwiftUI
import Charts
import PhotosUI
import UniformTypeIdentifiers

struct PhrasesView: View {
    @State private var list = PhraseBook.load()
    @State private var newPhrase = ""
    var body: some View {
        List {
            ForEach(list, id: \.self) { p in
                Text(p).contextMenu {
                    Button(role: .destructive) {
                        list.removeAll { $0 == p }; PhraseBook.save(list)
                    } label: { Label(String(localized: "删除"), systemImage: "trash") }
                }
            }
            Section {
                HStack {
                    TextField(String(localized: "新常用语"), text: $newPhrase)
                    Button(String(localized: "添加")) {
                        guard !newPhrase.isEmpty else { return }
                        list.append(newPhrase); PhraseBook.save(list); newPhrase = ""
                    }
                }
            }
        }
        .navigationTitle(String(localized: "常用语"))
    }
}
