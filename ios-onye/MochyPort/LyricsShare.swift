import Foundation
import SwiftUI

enum LyricsSharePolicy {
    static let maximumLines = 8
    static let maximumCharacters = 2_000

    static func quote(lines: [LyricLine], selected: Set<Int>, title: String?, artist: String?, includeMetadata: Bool) -> String {
        let chosen = lines.filter { selected.contains($0.id) && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .prefix(maximumLines).map(\.text).joined(separator: "\n")
        guard !chosen.isEmpty else { return "" }
        var output = chosen
        if includeMetadata {
            let names = [title, artist].compactMap { value -> String? in
                guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return nil }
                return String(value.prefix(200))
            }
            if !names.isEmpty { output += "\n\n" + names.joined(separator: " — ") }
        }
        return String(output.prefix(maximumCharacters))
    }
}

struct LyricsShareDraft: Identifiable {
    let id = UUID()
    let lines: [LyricLine]
    let title: String?
    let artist: String?
}

struct LyricsShareView: View {
    @Environment(\.dismiss) private var dismiss
    let lines: [LyricLine]
    let title: String?
    let artist: String?
    @State private var selected: Set<Int> = []
    @State private var includeMetadata = false

    private var quote: String {
        LyricsSharePolicy.quote(lines: lines, selected: selected, title: title, artist: artist, includeMetadata: includeMetadata)
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("Chọn tối đa 8 dòng; kiểm tra nội dung trước khi chia sẻ. Ứng dụng bạn chọn có thể nhận đoạn lời và thông tin bạn bật.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Toggle("Kèm tên bài và nghệ sĩ", isOn: $includeMetadata)
                }
                Section("Chọn dòng lời") {
                    ForEach(lines) { line in
                        Button {
                            if selected.contains(line.id) { selected.remove(line.id) }
                            else if selected.count < LyricsSharePolicy.maximumLines { selected.insert(line.id) }
                        } label: {
                            HStack(alignment: .top) {
                                Image(systemName: selected.contains(line.id) ? "checkmark.circle.fill" : "circle")
                                Text(line.text).foregroundStyle(.primary)
                            }
                        }
                        .disabled(!selected.contains(line.id) && selected.count >= LyricsSharePolicy.maximumLines)
                    }
                }
                if !quote.isEmpty {
                    Section("Xem trước") { Text(quote).textSelection(.enabled) }
                    Section { ShareLink(item: quote) { Label("Chia sẻ đoạn lời", systemImage: "square.and.arrow.up") } }
                }
            }
            .navigationTitle("Chia sẻ lời")
            .toolbar { Button("Đóng") { dismiss() } }
        }
    }
}
