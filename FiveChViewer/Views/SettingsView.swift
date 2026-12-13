import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @EnvironmentObject private var store: UserDataStore

    @State private var newNGKind: NGKind = .word
    @State private var newNGPattern = ""
    @State private var showingImporter = false
    @State private var pendingImportText: String? = nil
    @State private var resultMessage: String? = nil

    var body: some View {
        Form {
            displaySection
            ngSection
            dataSection
            aboutSection
        }
        .navigationTitle("設定")
        .fileImporter(isPresented: $showingImporter,
                      allowedContentTypes: [.json, .plainText]) { result in
            handleImportSelection(result)
        }
        .confirmationDialog("インポートすると現在のデータはすべて置き換わります。続けますか？",
                            isPresented: Binding(
                                get: { pendingImportText != nil },
                                set: { if !$0 { pendingImportText = nil } }),
                            titleVisibility: .visible) {
            Button("インポート", role: .destructive) {
                if let text = pendingImportText {
                    do {
                        try store.importJSONString(text)
                        resultMessage = "インポートしました。"
                    } catch {
                        resultMessage = "インポートに失敗しました: \(error.localizedDescription)"
                    }
                }
                pendingImportText = nil
            }
            Button("キャンセル", role: .cancel) {
                pendingImportText = nil
            }
        }
        .alert("データ", isPresented: Binding(
            get: { resultMessage != nil },
            set: { if !$0 { resultMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(resultMessage ?? "")
        }
    }

    // MARK: - 表示

    private var displaySection: some View {
        Section("表示") {
            Stepper(value: Binding(
                get: { store.settings.fontSize },
                set: { newValue in
                    var settings = store.settings
                    settings.fontSize = newValue
                    store.updateSettings(settings)
                }), in: 11...24) {
                HStack {
                    Text("本文の文字サイズ")
                    Spacer()
                    Text("\(store.settings.fontSize)")
                        .foregroundStyle(.secondary)
                }
            }
            Toggle("NGレスを完全に隠す", isOn: Binding(
                get: { store.settings.hideNg },
                set: { newValue in
                    var settings = store.settings
                    settings.hideNg = newValue
                    store.updateSettings(settings)
                }))
            Text("オフの場合は「NG (タップで表示)」と折りたたんで表示します。")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - NG ルール

    private var ngSection: some View {
        Section("NGルール") {
            if store.ngRules.isEmpty {
                Text("NGルールはありません")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(store.ngRules) { rule in
                    HStack {
                        Text(rule.kind.label)
                            .font(.caption)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.secondary.opacity(0.2), in: Capsule())
                        Text(rule.pattern)
                    }
                }
                .onDelete { offsets in
                    let rules = offsets.map { store.ngRules[$0] }
                    for rule in rules {
                        store.removeNGRule(rule)
                    }
                }
            }

            Picker("種類", selection: $newNGKind) {
                Text(NGKind.word.label).tag(NGKind.word)
                Text(NGKind.id.label).tag(NGKind.id)
                Text(NGKind.name.label).tag(NGKind.name)
            }
            HStack {
                TextField("NGにする文字列", text: $newNGPattern)
                    .autocorrectionDisabled()
                Button("追加") {
                    store.addNGRule(kind: newNGKind, pattern: newNGPattern)
                    newNGPattern = ""
                }
                .disabled(newNGPattern.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
    }

    // MARK: - データ

    private var dataSection: some View {
        Section {
            if let exportURL = store.exportFileURL() {
                ShareLink(item: exportURL) {
                    Label("データをエクスポート (JSON)", systemImage: "square.and.arrow.up")
                }
            }
            Button {
                showingImporter = true
            } label: {
                Label("データをインポート (JSON)", systemImage: "square.and.arrow.down")
            }
        } header: {
            Text("データ")
        } footer: {
            Text("お気に入り・履歴・既読位置・NGルール・設定を muse-5ch-viewer/1 形式のJSONでやり取りします。Museスペース版プロトタイプのエクスポートも取り込めます。")
        }
    }

    private var aboutSection: some View {
        Section("このアプリについて") {
            LabeledContent("名前", value: "5chビューア")
            LabeledContent("バージョン", value: "1.0")
            Text("5ch / pinkチャンネルの閲覧専用ビューアです。書き込み機能はありません。")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - インポート処理

    private func handleImportSelection(_ result: Result<URL, Error>) {
        switch result {
        case .success(let url):
            let accessing = url.startAccessingSecurityScopedResource()
            defer {
                if accessing { url.stopAccessingSecurityScopedResource() }
            }
            do {
                pendingImportText = try String(contentsOf: url, encoding: .utf8)
            } catch {
                resultMessage = "ファイルを読み込めませんでした: \(error.localizedDescription)"
            }
        case .failure(let error):
            resultMessage = "ファイル選択に失敗しました: \(error.localizedDescription)"
        }
    }
}
