import SwiftUI

struct LyricsReplacementDraft: Identifiable {
    let id = UUID()
    let trackID: String
    let title: String
    let source: String
    let original: String?
    let result: ImportedLyrics
}

enum LyricsReplacementPolicy {
    static func canApply(expectedTrack: String, currentTrack: String?, original: String?, current: String?) -> Bool {
        !expectedTrack.isEmpty && currentTrack == expectedTrack && original == current
    }
}

struct LyricsReplacementView: View {
    @EnvironmentObject private var library: LocalLibrary
    @Environment(\.dismiss) private var dismiss
    let draft: LyricsReplacementDraft
    let onSave: (String, ImportedLyrics) -> Void
    @State private var message: String?
    @State private var confirm = false

    private var key: String { "onye.lrc." + Data(draft.trackID.utf8).base64EncodedString() }

    var body: some View {
        NavigationStack {
            List {
                Section("Xem trước") {
                    Text(draft.title).font(.headline)
                    Text("Nguồn: \(draft.source) · \(draft.result.isTimed ? "đồng bộ" : "lời thường") · \(draft.result.lines.count) dòng")
                        .font(.caption).foregroundStyle(.secondary)
                    Text(draft.original == nil ? "Bài này chưa có lời lưu khi bắt đầu thao tác." : "Xác nhận sẽ thay lời đang lưu. Độ trễ lời riêng cho bài được giữ nguyên.")
                        .font(.footnote).foregroundStyle(.secondary)
                    ForEach(Array(draft.result.lines.prefix(30))) { line in
                        Text(line.text).textSelection(.enabled)
                    }
                    if draft.result.lines.count > 30 { Text("Chỉ hiện 30 dòng đầu; khi lưu sẽ giữ toàn bộ lời hợp lệ.").font(.caption).foregroundStyle(.secondary) }
                }
                Section { Button(draft.original == nil ? "Lưu lời" : "Thay lời đã lưu") { confirm = true } }
            }
            .navigationTitle("Xem trước lời")
            .toolbar { Button("Hủy") { dismiss() } }
            .confirmationDialog("Lưu lời này?", isPresented: $confirm, titleVisibility: .visible) {
                Button(draft.original == nil ? "Lưu lời" : "Thay lời đã lưu", role: draft.original == nil ? nil : .destructive) { save() }
                Button("Hủy", role: .cancel) { }
            } message: { Text("Lưu cho bài đã chọn trong Onye; không thay đổi tệp âm thanh hoặc LRC gốc.") }
            .alert("Không thể lưu lời", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("Đóng", role: .cancel) { message = nil }
            } message: { Text(message ?? "") }
        }
    }

    private func save() {
        let current = UserDefaults.standard.string(forKey: key)
        guard LyricsReplacementPolicy.canApply(expectedTrack: draft.trackID, currentTrack: library.current?.id,
                                               original: draft.original, current: current) else {
            message = "Bài đang phát hoặc lời đã thay đổi từ khi bắt đầu. Đóng màn này và thử lại để tránh ghi đè."; return
        }
        UserDefaults.standard.set(draft.result.storedText, forKey: key)
        onSave(draft.trackID, draft.result)
        dismiss()
    }
}
