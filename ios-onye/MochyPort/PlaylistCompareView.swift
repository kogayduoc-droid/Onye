import SwiftUI

struct PlaylistCompareView: View {
    @EnvironmentObject private var library: LocalLibrary
    @State private var a: UUID?
    @State private var b: UUID?
    @State private var operation = PlaylistCompareOperation.union
    @State private var keepMissing = true
    @State private var name = "Playlist kết hợp"
    @State private var plan: PlaylistComparePlan?
    @State private var confirming = false
    @State private var message: String?
    @State private var saved = false

    var body: some View {
        Form {
            Section("Nguồn") {
                Picker("Playlist A", selection: $a) {
                    Text("Chọn playlist").tag(Optional<UUID>.none)
                    ForEach(library.playlists) { list in Text(list.name).tag(Optional(list.id)) }
                }
                Picker("Playlist B", selection: $b) {
                    Text("Chọn playlist").tag(Optional<UUID>.none)
                    ForEach(library.playlists) { list in Text(list.name).tag(Optional(list.id)) }
                }
                Picker("Kết quả", selection: $operation) {
                    ForEach(PlaylistCompareOperation.allCases) { op in Text(op.rawValue).tag(op) }
                }
                Toggle("Giữ tham chiếu thiếu tệp", isOn: $keepMissing)
                Text("So sánh theo ID tên tệp chính xác, không nhận diện hai bản thu giống nhau. Gộp giữ thứ tự A rồi thêm phần chỉ có trong B; chung và chỉ A giữ thứ tự A, chỉ B giữ thứ tự B.")
                    .font(.footnote).foregroundStyle(.secondary)
                Button("Xem trước") { preview() }.disabled(a == nil || b == nil || a == b)
            }
            if let plan = plan {
                Section("Bản xem trước") {
                    Text("Chung: \(plan.common) · Chỉ A: \(plan.onlyA) · Chỉ B: \(plan.onlyB)")
                    Text("Kết quả: \(plan.result.count) tham chiếu · thiếu tệp trong phạm vi kết quả: \(plan.missing)")
                    if !plan.keepMissing { Text("Bỏ \(plan.excludedMissing) tham chiếu thiếu tệp.") }
                    NavigationLink("Xem chi tiết và xuất CSV") { PlaylistCompareDetailView(plan: plan) }
                    Text("Thiếu tệp dựa trên thư viện đang tải, không kiểm tra từng tệp trên ổ. Nếu ID kết quả mơ hồ, thao tác bị từ chối thay vì coi là tệp thiếu. Nguồn và thư viện sẽ được kiểm tra lại trước khi lưu.")
                        .font(.footnote).foregroundStyle(.secondary)
                    TextField("Tên playlist mới", text: $name)
                    Button("Tạo playlist mới") { confirming = true }.disabled(plan.result.isEmpty || saved)
                    Text("Chỉ tạo playlist mới, không sửa hai playlist nguồn, nhạc, lời hoặc hàng đợi. Giới hạn 50.000 mục.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("So sánh playlist")
        .onChange(of: a) { _ in plan = nil; saved = false }
        .onChange(of: b) { _ in plan = nil; saved = false }
        .onChange(of: operation) { _ in plan = nil; saved = false }
        .onChange(of: keepMissing) { _ in plan = nil; saved = false }
        .confirmationDialog("Tạo playlist mới?", isPresented: $confirming, titleVisibility: .visible) {
            if let snapshot = plan {
                Button("Tạo \(snapshot.result.count) mục") {
                    if let error = library.savePlaylistComparison(snapshot, name: name) { message = error; plan = nil }
                    else { saved = true; message = "Đã tạo playlist mới với \(snapshot.result.count) tham chiếu. Hai playlist nguồn không thay đổi." }
                }
            }
            Button("Hủy", role: .cancel) { }
        } message: { Text("Chỉ tạo một playlist cục bộ mới, có thể bao gồm tham chiếu thiếu nếu bạn chọn giữ.") }
        .alert("So sánh playlist", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("Đóng", role: .cancel) { message = nil }
        } message: { Text(message ?? "") }
    }

    private func preview() {
        saved = false
        guard let first = a, let second = b,
              let result = library.playlistComparison(a: first, b: second, operation: operation, keepMissing: keepMissing) else {
            plan = nil
            message = "Không thể lập bản xem trước: nguồn không hợp lệ, có ID trùng/mơ hồ trong kết quả hoặc vượt 50.000 mục."
            return
        }
        plan = result
    }
}
