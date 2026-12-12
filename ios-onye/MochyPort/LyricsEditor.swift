import SwiftUI

struct LyricsEditorDraft: Identifiable {
    let id = UUID()
    let trackID: String
    let original: String?
    let title: String
}

struct LyricsEditorView: View {
    @EnvironmentObject private var library: LocalLibrary
    @Environment(\.dismiss) private var dismiss
    let draft: LyricsEditorDraft
    let onSave: (String, ImportedLyrics) -> Void
    @State private var text = ""
    @State private var timed = true
    @State private var saving = false
    @State private var message: String?

    private var key: String { "onye.lrc." + Data(draft.trackID.utf8).base64EncodedString() }

    var body: some View {
        NavigationStack {
            VStack(spacing: 8) {
                Text(draft.title).font(.headline).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                Picker("Loại lời", selection: $timed) {
                    Text("LRC đồng bộ").tag(true)
                    Text("Lời thường").tag(false)
                }.pickerStyle(.segmented).disabled(saving)
                Text(timed ? "Mỗi dòng LRC cần mốc như [00:12.50]." : "Lời thường không tự cuộn hoặc tua.")
                    .font(.footnote).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
                TextEditor(text: $text)
                    .font(.body.monospaced()).disabled(saving)
                    .accessibilityLabel("Nội dung lời bài hát")
                if saving { ProgressView("Đang kiểm tra lời…") }
            }
            .padding()
            .interactiveDismissDisabled(saving)
            .navigationTitle("Sửa lời")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) { Button("Hủy") { dismiss() }.disabled(saving) }
                ToolbarItem(placement: .navigationBarTrailing) { Button("Lưu") { save() }.disabled(saving) }
            }
            .onAppear {
                let raw = draft.original ?? ""
                timed = !raw.hasPrefix(LyricsImport.plainMarker)
                text = timed ? raw : String(raw.dropFirst(LyricsImport.plainMarker.count))
            }
            .alert("Không lưu được lời", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("Đóng", role: .cancel) { message = nil }
            } message: { Text(message ?? "") }
        }
    }

    private func save() {
        guard !saving else { return }
        guard text.utf8.count <= LRCParser.maximumBytes else { message = "Lời vượt giới hạn 1 MB."; return }
        let value = text
        let ext = timed ? "lrc" : "txt"
        saving = true
        Task {
            defer { saving = false }
            do {
                let result = try await Task.detached(priority: .userInitiated) {
                    try LyricsImport.prepare(Data(value.utf8), fileExtension: ext)
                }.value
                guard library.current?.id == draft.trackID else {
                    message = "Bài đang phát đã đổi. Sao chép nội dung nếu cần rồi mở lại cho đúng bài."; return
                }
                guard UserDefaults.standard.string(forKey: key) == draft.original else {
                    message = "Lời đã thay đổi trong lúc chỉnh sửa. Sao chép nội dung nếu cần rồi mở lại để tránh ghi đè."; return
                }
                UserDefaults.standard.set(result.storedText, forKey: key)
                onSave(draft.trackID, result)
                dismiss()
            } catch BoundedFileReader.Failure.tooLarge {
                message = "Lời vượt giới hạn 1 MB."
            } catch {
                message = "Không có lời hợp lệ hoặc vượt giới hạn số dòng/độ dài dòng. LRC cần ít nhất một mốc thời gian."
            }
        }
    }
}
