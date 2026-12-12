import SwiftUI

/// Chụp ID theo thứ tự lúc mở, sau đó đối chiếu lại thư viện khi người dùng xác nhận.
struct CollectionSnapshotView: View {
    @EnvironmentObject private var library: LocalLibrary
    @Environment(\.dismiss) private var dismiss
    let items: [QueuePlaylistItem]
    @State private var name = "Danh sách động"
    @State private var confirm = false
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
                    Text("Không còn trên máy hoặc ID không hợp lệ: \(plan.unavailable) · Mục trùng: \(plan.duplicates)")
                    Text("Bài máy chủ: \(plan.remote) · Vượt giới hạn: \(plan.overLimit)")
                    Text("Tối đa 50.000 bài. Kiểm tra lại tính khả dụng khi xác nhận; bài không còn trên máy sẽ bỏ qua và được báo.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Button("Tiếp tục") { confirm = true }.disabled(saved || plan.ids.isEmpty)
                }
            }
            .navigationTitle("Tạo playlist cố định")
            .toolbar { Button("Đóng") { dismiss() } }
            .confirmationDialog("Tạo playlist mới?", isPresented: $confirm, titleVisibility: .visible) {
                Button("Tạo playlist") {
                    let outcome = library.saveCollectionAsPlaylist(name: name, items: items)
                    if let plan = outcome.plan {
                        saved = true
                        result = "Đã tạo playlist với \(plan.ids.count) bài; bỏ qua \(plan.unavailable) mục không khả dụng, \(plan.duplicates) mục trùng, \(plan.remote) mục máy chủ và \(plan.overLimit) vượt giới hạn."
                    } else { result = outcome.error ?? "Không thể tạo playlist." }
                }
                Button("Hủy", role: .cancel) { }
            } message: { Text("Tạo danh sách cố định từ ảnh chụp, không sửa quy tắc, hàng đợi hoặc tệp nhạc.") }
            .alert("Tạo playlist", isPresented: Binding(get: { result != nil }, set: { if !$0 { result = nil } })) {
                Button("Đóng") { result = nil; if saved { dismiss() } }
            } message: { Text(result ?? "") }
        }
    }
}
