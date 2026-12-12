import Foundation
import SwiftUI

struct SubsonicArtistInfo: Decodable {
    let biography: String?
    let musicBrainzId: String?
}
struct SubsonicAlbumInfo: Decodable {
    let notes: String?
    let musicBrainzId: String?
}
struct SubsonicCollectionInfo: Identifiable {
    let id = UUID()
    let title: String
    let kind: String
    let text: String?
    let musicBrainzID: String?
}

enum SubsonicCollectionInfoPolicy {
    /// Văn bản từ server là dữ liệu không tin cậy; không phân tích HTML hoặc tự mở URL.
    static func cleanText(_ text: String?) -> String? {
        guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        return String(text.prefix(20_000))
    }
    static func musicBrainzID(_ text: String?) -> String? {
        guard let text = text, text.utf8.count == 36, let id = UUID(uuidString: text) else { return nil }
        return id.uuidString.lowercased()
    }
}

struct SubsonicCollectionInfoView: View {
    @Environment(\.dismiss) private var dismiss
    let info: SubsonicCollectionInfo
    var body: some View {
        NavigationStack {
            List {
                Section(info.kind) { Text(info.title).font(.headline) }
                Section("Mô tả từ máy chủ") {
                    if let text = info.text { Text(verbatim: text).textSelection(.enabled) }
                    else { Text("Máy chủ không cung cấp mô tả.").foregroundStyle(.secondary) }
                }
                if let id = info.musicBrainzID {
                    Section("MusicBrainz ID") { Text(id).textSelection(.enabled).font(.caption.monospaced()) }
                }
                Text("Nội dung do máy chủ cung cấp, có thể không chính xác hoặc chứa liên kết; Onye không tự mở liên kết hoặc tải ảnh từ phần này.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            .navigationTitle("Thông tin")
            .toolbar { Button("Đóng") { dismiss() } }
        }
    }
}
