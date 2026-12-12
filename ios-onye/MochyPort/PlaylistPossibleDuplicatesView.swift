import SwiftUI

struct PlaylistPossibleDuplicatesView: View {
    @EnvironmentObject private var library: LocalLibrary
    @Environment(\.dismiss) private var dismiss
    let playlistID: UUID
    @State private var selected = Set<String>()
    @State private var pending: PlaylistDuplicateRemoval?
    @State private var message: String?

    var body: some View {
        let scan = library.playlistPossibleDuplicates(playlistID)
        NavigationStack {
            List {
                Section {
                    Text("Gợi ý khi tên bài và nghệ sĩ giống nhau sau chuẩn hóa hoa/thường, dấu và khoảng trắng. Không kiểm tra nội dung, thời lượng hoặc phiên bản; bản live/remix có thể khác nhau. Không tự chọn hoặc xóa bài nào.")
                        .font(.footnote).foregroundStyle(.secondary)
                    if let scan = scan {
                        Text("\(scan.groups.count) nhóm · bỏ qua \(scan.missingCount) mục thiếu và \(scan.skippedMetadata) bài thiếu tên/nghệ sĩ hợp lệ.").font(.caption).foregroundStyle(.secondary)
                    } else { Text("Không thể phân tích: playlist không còn, dữ liệu không hợp lệ hoặc vượt 10.000 mục.").foregroundStyle(.secondary) }
                    Button("Bỏ chọn tất cả") { selected.removeAll() }.disabled(selected.isEmpty)
                    if library.playlistRemovalUndo?.playlistID == playlistID {
                        Button("Hoàn tác lần gỡ gần nhất") {
                            switch library.undoPlaylistRemoval(playlistID) {
                            case .restored: selected.removeAll(); message = "Đã khôi phục các mục và thứ tự trước lần gỡ."
                            case .conflict: message = "Playlist đã thay đổi; không hoàn tác."
                            case .unavailable: message = "Không có thao tác để hoàn tác."
                            case .encodingFailed: message = "Không thể lưu playlist."
                            }
                        }
                    }
                }
                if let scan = scan {
                    if scan.groups.isEmpty { Text("Chưa phát hiện nhóm theo thông tin hiện có.").foregroundStyle(.secondary) }
                    ForEach(scan.groups) { group in
                        Section("\(group.items.first?.title ?? "") · \(group.items.first?.artist ?? "")") {
                            ForEach(group.items, id: \.id) { item in
                                Button {
                                    if selected.contains(item.id) { selected.remove(item.id) }
                                    else if selected.count < PlaylistPolicy.maximumRemovalBatch { selected.insert(item.id) }
                                    else { message = "Tối đa 1.000 mục mỗi lần." }
                                } label: {
                                    HStack {
                                        Image(systemName: selected.contains(item.id) ? "checkmark.circle.fill" : "circle")
                                        VStack(alignment: .leading) {
                                            Text(item.title).foregroundStyle(.primary)
                                            Text(item.id).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Bài có thể trùng")
            .toolbar { Button("Đóng") { dismiss() } }
            .safeAreaInset(edge: .bottom) {
                HStack {
                    Text("Đã chọn \(selected.count)")
                    Spacer()
                    Button("Xem lại lựa chọn", role: .destructive) {
                        guard let scan = scan, let plan = PlaylistPossibleDuplicates.removal(scan: scan, selected: selected) else {
                            message = "Hãy chọn các mục đang hiện và để lại ít nhất một bài trong mỗi nhóm."; return
                        }
                        pending = plan
                    }.disabled(selected.isEmpty)
                }.padding().background(.ultraThinMaterial)
            }
            .confirmationDialog("Gỡ khỏi playlist?", isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }), titleVisibility: .visible) {
                if let plan = pending {
                    Button("Gỡ \(plan.selected.count) mục", role: .destructive) {
                        if library.applyPossibleDuplicateRemoval(plan) {
                            selected.removeAll(); message = "Đã gỡ mục đã chọn. Có thể hoàn tác trong phiên nếu playlist chưa đổi."
                        } else { message = "Playlist hoặc thông tin bài đã đổi; chưa gỡ. Hãy kiểm tra lại." }
                        pending = nil
                    }
                }
                Button("Hủy", role: .cancel) { pending = nil }
            } message: { Text("Chỉ gỡ các mục bạn chọn khỏi playlist, không xóa tệp hoặc playlist khác. Không thể xác nhận các bản ghi là giống nhau.") }
            .alert("Playlist", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("Đóng", role: .cancel) { message = nil }
            } message: { Text(message ?? "") }
        }
    }
}
