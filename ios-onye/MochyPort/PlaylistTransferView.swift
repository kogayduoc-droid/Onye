import SwiftUI

struct PlaylistTransferView: View {
    @EnvironmentObject private var library: LocalLibrary
    @Environment(\.dismiss) private var dismiss
    let sourceID: UUID
    @State private var targetID: UUID?
    @State private var keepMissing = false
    @State private var batchIndex = 0
    @State private var manualSelection = false
    @State private var selected = Set<String>()
    @State private var query = ""
    @State private var plan: PlaylistTransferPlan?
    @State private var confirm = false
    @State private var message: String?

    var body: some View {
        let sourceIDs = library.playlists.first(where: { $0.id == sourceID })?.trackIDs ?? []
        let sourceCount = sourceIDs.count
        let lastBatch = max(0, (sourceCount - 1) / PlaylistPolicy.maximumAddBatch)
        let batchIDs = Array(sourceIDs.dropFirst(min(batchIndex, lastBatch) * PlaylistPolicy.maximumAddBatch).prefix(PlaylistPolicy.maximumAddBatch))
        let tracks = library.localIndex.unique
        let needle = LibrarySearch.normalized(query)
        let visible = batchIDs.filter { id in
            guard let track = tracks[id] else { return LibrarySearch.matches(needle: needle, fields: [id]) }
            return LibrarySearch.matchesTrack(needle: needle, title: library.displayTitle(track), artist: library.displayArtist(track),
                                              album: library.displayAlbum(track), genre: library.effectiveGenre(track), filename: id)
        }
        NavigationStack {
            Form {
                Section("Nguồn và đích") {
                    Text("Nguồn: \(library.playlists.first(where: { $0.id == sourceID })?.name ?? "Không còn")")
                    Picker("Playlist đích", selection: $targetID) {
                        Text("Chọn playlist").tag(Optional<UUID>.none)
                        ForEach(library.playlists.filter { $0.id != sourceID }) { playlist in
                            Text(playlist.name).tag(Optional(playlist.id))
                        }
                    }
                    Toggle("Giữ cả tham chiếu thiếu hoặc trùng định danh", isOn: $keepMissing)
                    Stepper("Lô \(min(batchIndex, lastBatch) + 1)/\(lastBatch + 1)", value: Binding(get: { min(batchIndex, lastBatch) }, set: { batchIndex = $0 }), in: 0...lastBatch)
                    Toggle("Chọn từng bài trong lô", isOn: $manualSelection)
                    Text("Chỉ thêm vào cuối playlist đích; giữ nguyên nguồn và thứ tự, bỏ ID tên tệp đã có. Mỗi lần chỉ xét 1.000 mục thuộc lô được chọn. Không kiểm tra hai tệp khác tên có cùng nội dung.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Button("Xem trước") {
                        guard let target = targetID, let result = library.playlistTransferPlan(source: sourceID, target: target, keepMissing: keepMissing, batchIndex: batchIndex, selectedIDs: manualSelection ? selected : nil) else {
                            plan = nil; message = "Không thể xem trước: playlist không còn hoặc dữ liệu không hợp lệ."; return
                        }
                        plan = result
                    }.disabled(targetID == nil || (manualSelection && selected.isEmpty))
                }
                if manualSelection {
                    Section("Chọn bài trong lô (\(selected.count))") {
                        TextField("Tìm tên bài, nghệ sĩ hoặc tệp", text: $query)
                        Button("Chọn các mục đang hiện") { selected.formUnion(visible) }.disabled(visible.isEmpty)
                        Button("Bỏ chọn tất cả") { selected.removeAll() }.disabled(selected.isEmpty)
                        Text("Lựa chọn được giữ khi tìm kiếm; kể cả mục ẩn cũng sẽ được xét. Đổi lô sẽ xóa lựa chọn.")
                            .font(.footnote).foregroundStyle(.secondary)
                        ForEach(Array(visible.enumerated()), id: \.offset) { entry in
                            let id = entry.element
                            Button {
                                if selected.contains(id) { selected.remove(id) } else { selected.insert(id) }
                            } label: {
                                HStack {
                                    Image(systemName: selected.contains(id) ? "checkmark.circle.fill" : "circle")
                                    VStack(alignment: .leading) {
                                        Text(tracks[id].map { library.displayTitle($0) } ?? id).foregroundStyle(.primary)
                                        Text(tracks[id].map { library.displayArtist($0) + " · " + id } ?? "Thiếu hoặc trùng định danh · " + id)
                                            .font(.caption).foregroundStyle(.secondary).lineLimit(2)
                                    }
                                }
                            }
                        }
                    }
                }
                if let plan = plan {
                    Section("Bản xem trước") {
                        Text("Sẽ thêm \(plan.appended.count) mục, gồm \(plan.missingIncluded) tham chiếu thiếu hoặc trùng định danh.")
                        if plan.selectedIDs != nil { Text("Không chọn \(plan.notSelected) mục trong lô.") }
                        Text("Bỏ qua \(plan.duplicateCount) mục đã có, \(plan.missingSkipped) mục thiếu hoặc trùng định danh, \(plan.beyondBatch) mục thuộc lô khác và \(plan.beyondCapacity) mục vượt dung lượng playlist.")
                        Text("Trạng thái tệp dựa trên thư viện đang tải; tên tệp không chứng minh nội dung. Kiểm tra lại hai playlist và trạng thái trong lô trước khi lưu.")
                            .font(.footnote).foregroundStyle(.secondary)
                        if !plan.appended.isEmpty {
                            DisclosureGroup("Tên các mục sẽ thêm") {
                                ForEach(plan.appended, id: \.self) { id in Text(id).font(.caption).textSelection(.enabled) }
                            }
                        }
                        Button("Thêm vào playlist đích") { confirm = true }.disabled(plan.appended.isEmpty)
                    }
                }
                if let target = targetID, library.playlistAddUndo?.playlistID == target {
                    Section {
                        Button("Hoàn tác lần thêm gần nhất vào playlist đích") {
                            switch library.undoPlaylistAdd(target) {
                            case .restored: plan = nil; message = "Đã hoàn tác lần thêm gần nhất."
                            case .conflict: message = "Playlist đích đã thay đổi; không hoàn tác."
                            case .unavailable: message = "Không còn thao tác để hoàn tác."
                            case .encodingFailed: message = "Không thể lưu playlist."
                            }
                        }
                        Text("Hoàn tác là lần thêm gần nhất, có thể là thao tác khác; chỉ có trong phiên và từ chối nếu playlist đích đã đổi.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Thêm sang playlist")
            .toolbar { Button("Đóng") { dismiss() } }
            .onChange(of: targetID) { _ in plan = nil }
            .onChange(of: keepMissing) { _ in plan = nil }
            .onChange(of: batchIndex) { _ in selected.removeAll(); plan = nil }
            .onChange(of: manualSelection) { _ in selected.removeAll(); plan = nil }
            .onChange(of: selected) { _ in plan = nil }
            .onChange(of: sourceIDs) { updated in
                let maximum = max(0, (updated.count - 1) / PlaylistPolicy.maximumAddBatch)
                batchIndex = min(batchIndex, maximum)
                let currentBatch = Set(updated.dropFirst(batchIndex * PlaylistPolicy.maximumAddBatch).prefix(PlaylistPolicy.maximumAddBatch))
                selected.formIntersection(currentBatch)
                plan = nil
            }
            .confirmationDialog("Thêm vào playlist đích?", isPresented: $confirm, titleVisibility: .visible) {
                if let plan = plan {
                    Button("Thêm \(plan.appended.count) mục") {
                        if library.applyPlaylistTransfer(plan) { message = "Đã thêm \(plan.appended.count) mục vào playlist đích." }
                        else { message = "Nguồn, đích hoặc thư viện đã thay đổi, đang nhập/tải hoặc không lưu được; chưa thêm. Hãy xem trước lại." }
                        self.plan = nil
                    }
                }
                Button("Hủy", role: .cancel) { }
            } message: { Text("Không xóa hoặc di chuyển bài khỏi playlist nguồn, không chạm đến tệp nhạc hay playlist máy chủ.") }
            .alert("Playlist", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("Đóng", role: .cancel) { message = nil }
            } message: { Text(message ?? "") }
        }
    }
}
