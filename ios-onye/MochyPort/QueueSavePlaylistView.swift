import SwiftUI

struct QueueSavePlaylistView: View {
    @EnvironmentObject private var library: LocalLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var name = "Hàng đợi"
    @State private var message: String?
    @State private var saved = false

    var body: some View {
        let plan = library.queuePlaylistPlan()
        NavigationStack {
            Form {
                Section("Playlist mới trên máy") {
                    TextField("Tên playlist", text: $name).disabled(saved)
                    Text("Lưu theo thứ tự hàng đợi đang hiển thị, gồm bài đang phát; thứ tự này có thể khác thứ tự phát ngẫu nhiên.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section("Xem trước") {
                    Text("Sẽ lưu: \(plan.ids.count) bài trên máy")
                    Text("Bài máy chủ bỏ qua: \(plan.remote)")
                    Text("Không còn trên máy, URL đã đổi hoặc ID không hợp lệ/trùng: \(plan.unavailable)")
                    Text("Mục trùng: \(plan.duplicates) · Vượt giới hạn: \(plan.overLimit)")
                    Text("Không lưu URL máy chủ hoặc token; không thay đổi hàng đợi. Tối đa 50.000 bài mỗi playlist.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section {
                    Button("Tạo playlist") {
                        let result = library.saveQueueAsPlaylist(name: name, expected: plan)
                        if let plan = result.plan {
                            saved = true
                            message = "Đã tạo playlist với \(plan.ids.count) bài; bỏ qua \(plan.remote) bài máy chủ, \(plan.unavailable) không hợp lệ, URL đã đổi hoặc không còn trên máy, \(plan.duplicates) mục trùng và \(plan.overLimit) vượt giới hạn."
                        } else { message = result.error ?? "Không thể tạo playlist." }
                    }.disabled(saved || plan.ids.isEmpty)
                }
            }
            .navigationTitle("Lưu hàng đợi")
            .toolbar { Button("Đóng") { dismiss() } }
            .alert("Lưu hàng đợi", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("Đóng") { message = nil; if saved { dismiss() } }
            } message: { Text(message ?? "") }
        }
    }
}
