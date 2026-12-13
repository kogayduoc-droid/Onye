import SwiftUI

private struct PendingCollectionPlaylist {
    let name: String
    let plan: QueuePlaylistPlan
}

/// Chụp ID và URL theo thứ tự lúc mở, sau đó đối chiếu lại thư viện khi người dùng xác nhận.
struct CollectionSnapshotView: View {
    @EnvironmentObject private var library: LocalLibrary
    @Environment(\.dismiss) private var dismiss
    let items: [QueuePlaylistItem]
    @State private var name = "Danh sách động"
    @State private var confirm = false
    @State private var pending: PendingCollectionPlaylist?
    @State private var result: String?
    @State private var saved = false

    var body: some View {
        let plan = library.collectionPlaylistPlan(items: items)
        NavigationStack {
            Form {
                Section("Playlist cố định") {
                    TextField("Tên playlist", text: $name).disabled(saved)
                    Text("Chụp những bài và thứ tự đã hiện lúc mở màn này, bao gồm bộ lọc tìm kiếm; không tự cập nhật khi quy tắc hoặc thư viện thay đổi. Playlist mới không chứa tệp nhạc.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section("Xem trước") {
                    Text("Số mục đã chụp: \(items.count) · Có thể lưu: \(plan.ids.count)")
                    Text("Không còn trên máy, URL đã đổi hoặc ID không hợp lệ/trùng: \(plan.unavailable) · Mục trùng: \(plan.duplicates)")
                    Text("Bài máy chủ: \(plan.remote) · Vượt giới hạn: \(plan.overLimit)")
                    Text("Tối đa 50.000 bài. Nếu kết quả thay đổi trước lúc xác nhận, Onye sẽ không tạo playlist và yêu cầu xem lại.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Button("Tiếp tục") {
                        pending = PendingCollectionPlaylist(name: name, plan: plan)
                        confirm = true
                    }.disabled(saved || plan.ids.isEmpty)
                }
            }
            .navigationTitle("Tạo playlist cố định")
            .toolbar { Button("Đóng") { dismiss() } }
            .confirmationDialog("Tạo playlist mới?", isPresented: $confirm, titleVisibility: .visible) {
                Button("Tạo playlist") {
                    guard let captured = pending else { result = "Chưa có bản xem trước. Hãy thử lại."; return }
                    pending = nil
                    let outcome = library.saveCollectionAsPlaylist(name: captured.name, items: items, expected: captured.plan)
                    if let plan = outcome.plan {
                        saved = true
                        result = "Đã tạo playlist với \(plan.ids.count) bài; bỏ qua \(plan.unavailable) mục không khả dụng, \(plan.duplicates) mục trùng, \(plan.remote) mục máy chủ và \(plan.overLimit) vượt giới hạn."
                    } else { result = outcome.error ?? "Không thể tạo playlist." }
                }
                Button("Hủy", role: .cancel) { pending = nil }
            } message: {
                Text("Tạo playlist cố định \(pending?.name ?? "") với \(pending?.plan.ids.count ?? 0) bài từ ảnh chụp. Không sửa quy tắc, hàng đợi hoặc tệp nhạc.")
            }
            .alert("Tạo playlist", isPresented: Binding(get: { result != nil }, set: { if !$0 { result = nil } })) {
                Button("Đóng") { result = nil; if saved { dismiss() } }
            } message: { Text(result ?? "") }
        }
    }
}
