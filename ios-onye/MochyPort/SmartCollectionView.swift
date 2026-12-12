import SwiftUI

struct SmartCollectionView: View {
    @EnvironmentObject private var library: LocalLibrary
    @Environment(\.dismiss) private var dismiss
    @AppStorage("onye.smart.listenRule") private var ruleName = SmartListenRule.all.rawValue
    @AppStorage("onye.smart.favoriteOnly") private var favoriteOnly = false
    @AppStorage("onye.smart.downloadedOnly") private var downloadedOnly = false
    @AppStorage("onye.smart.sort") private var sortName = LibrarySort.title.rawValue
    @AppStorage("onye.smart.artist") private var artistFilter = ""
    @AppStorage("onye.smart.album") private var albumFilter = ""
    @AppStorage("onye.smart.genre") private var genreFilter = ""
    @AppStorage("onye.smart.minimumPlays") private var minimumPlays = 0
    @State private var query = ""
    @State private var showPlayer = false
    @State private var saveName = ""
    @State private var showSave = false
    @State private var selectedID: UUID?
    @State private var confirmOverwrite = false
    @State private var pendingDelete: UUID?
    @State private var message: String?

    var body: some View {
        let rule = SmartListenRule(rawValue: ruleName) ?? .all
        let now = Date().timeIntervalSince1970
        let artistNeedle = LibrarySearch.normalized(artistFilter)
        let albumNeedle = LibrarySearch.normalized(albumFilter)
        let genreNeedle = LibrarySearch.normalized(genreFilter)
        let minimum = SmartCollectionRules.countThresholds.contains(minimumPlays) ? minimumPlays : 0
        let tracks = library.filteredTracks(query: query, favoritesOnly: favoriteOnly, downloadedOnly: downloadedOnly,
                                            sort: LibrarySort(rawValue: sortName) ?? .title).filter {
            (library.localPlayCounts[$0.id] ?? 0) >= minimum &&
            SmartCollectionRules.matches(rule: rule, count: library.localPlayCounts[$0.id] ?? 0,
                                         lastListen: library.localLastListens[$0.id], now: now) &&
            SmartCollectionRules.matchesMetadata(artist: library.effectiveArtist($0), album: library.effectiveAlbum($0),
                                                 genre: library.effectiveGenre($0), artistNeedle: artistNeedle,
                                                 albumNeedle: albumNeedle, genreNeedle: genreNeedle)
        }
        NavigationStack {
            List {
                Section("Bộ quy tắc đã lưu") {
                    Text("Lưu tối đa 100 bộ. Chạm để nạp; thay đổi hiện tại chỉ được lưu khi bạn chọn lưu mới hoặc ghi đè.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Button("Lưu thành bộ mới") { saveName = ""; showSave = true }
                    if let id = selectedID, library.smartCollections.contains(where: { $0.id == id }) {
                        Button("Ghi đè bộ đang chọn") { confirmOverwrite = true }
                    }
                    if library.smartCollections.isEmpty { Text("Chưa có bộ nào.").foregroundStyle(.secondary) }
                    ForEach(library.smartCollections) { saved in
                        HStack {
                            Button { load(saved) } label: {
                                HStack {
                                    Text(saved.name)
                                    if selectedID == saved.id { Image(systemName: "checkmark") }
                                }
                            }
                            Spacer()
                            Button(role: .destructive) { pendingDelete = saved.id } label: { Image(systemName: "trash") }
                                .buttonStyle(.borderless).accessibilityLabel("Xóa bộ \(saved.name)")
                        }
                    }
                }
                Section("Quy tắc") {
                    Picker("Lượt nghe", selection: $ruleName) {
                        ForEach(SmartListenRule.allCases) { Text($0.label).tag($0.rawValue) }
                    }
                    Picker("Lượt nghe tối thiểu", selection: $minimumPlays) {
                        ForEach(SmartCollectionRules.countThresholds, id: \.self) { count in
                            Text(count == 0 ? "Không giới hạn" : "\(count) lượt").tag(count)
                        }
                    }
                    TextField("Nghệ sĩ chứa…", text: $artistFilter)
                    TextField("Album chứa…", text: $albumFilter)
                    TextField("Thể loại chứa…", text: $genreFilter)
                    Button("Xóa điều kiện nghệ sĩ, album và thể loại") {
                        artistFilter = ""; albumFilter = ""; genreFilter = ""
                    }
                    Text("Điều kiện chữ tìm một phần, không phân biệt hoa hoặc dấu; để trống để bỏ điều kiện. Metadata thiếu không khớp điều kiện chữ. Quy tắc mâu thuẫn có thể cho kết quả rỗng.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Toggle("Chỉ bài yêu thích", isOn: $favoriteOnly)
                    Toggle("Chỉ bản tải được nhận diện", isOn: $downloadedOnly)
                    Picker("Sắp xếp", selection: $sortName) {
                        ForEach(LibrarySort.allCases) { Text($0.label).tag($0.rawValue) }
                    }
                    Text("Các điều kiện kết hợp với nhau. Chỉ tính nhạc cục bộ; lượt nghe là ước lượng khi nghe đủ điều kiện, không bao gồm luồng máy chủ. Thời điểm là lúc ghi nhận lượt, không phải lần bấm phát. Mốc thời gian tính theo 24 giờ; các bài chưa có mốc cũng thuộc nhóm chưa ghi lượt trong 30 ngày.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Text("Tìm kiếm tiếp tục lọc danh sách. Phát, trộn và thêm vào hàng đợi dùng các bài đang hiện; bộ quy tắc đã lưu có trong bản sao lưu JSON.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Text("\(tracks.count) bài phù hợp")
                    if !tracks.isEmpty { CollectionPlaybackControls(tracks: tracks) }
                }
                Section("Kết quả") {
                    if tracks.isEmpty { Text("Không có bài phù hợp.").foregroundStyle(.secondary) }
                    ForEach(tracks) { track in
                        Button {
                            library.play(track, in: tracks)
                            showPlayer = true
                        } label: {
                            HStack {
                                CoverThumbnail(image: library.artwork(for: track.id), size: 42)
                                    .onAppear { library.ensureLocalArtwork(for: track) }
                                VStack(alignment: .leading) {
                                    Text(library.displayTitle(track)).foregroundStyle(.primary)
                                    Text(library.displayArtist(track)).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text("\(library.localPlayCounts[track.id] ?? 0) lượt").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .searchable(text: $query, prompt: "Tìm trong danh sách động")
            .navigationTitle("Danh sách động")
            .toolbar { Button("Đóng") { dismiss() } }
            .sheet(isPresented: $showPlayer) { PlayerView().environmentObject(library) }
            .alert("Lưu bộ quy tắc mới", isPresented: $showSave) {
                TextField("Tên bộ quy tắc", text: $saveName)
                Button("Lưu") { saveNew() }
                Button("Hủy", role: .cancel) { }
            } message: { Text("Tối đa 120 ký tự; từ khóa tìm kiếm hiện tại cũng được lưu.") }
            .confirmationDialog("Ghi đè bộ đang chọn?", isPresented: $confirmOverwrite, titleVisibility: .visible) {
                Button("Ghi đè", role: .destructive) { overwrite() }
                Button("Hủy", role: .cancel) { }
            } message: { Text("Bộ quy tắc trước đó sẽ được thay bằng các điều kiện và từ khóa hiện tại; nhạc và playlist không thay đổi.") }
            .confirmationDialog("Xóa bộ quy tắc?", isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }), titleVisibility: .visible) {
                Button("Xóa bộ quy tắc", role: .destructive) {
                    if let id = pendingDelete {
                        if !library.deleteSmartCollection(id) { message = "Không thể xóa bộ quy tắc." }
                        if selectedID == id { selectedID = nil }
                    }
                    pendingDelete = nil
                }
                Button("Hủy", role: .cancel) { pendingDelete = nil }
            } message: { Text("Chỉ xóa bộ điều kiện đã lưu; nhạc và playlist không bị xóa.") }
            .alert("Danh sách động", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("Đóng", role: .cancel) { message = nil }
            } message: { Text(message ?? "") }
        }
    }

    private func load(_ saved: SavedSmartCollection) {
        selectedID = saved.id
        ruleName = saved.rule
        favoriteOnly = saved.favoriteOnly
        downloadedOnly = saved.downloadedOnly
        sortName = saved.sort
        query = saved.query
        artistFilter = saved.artistFilter ?? ""
        albumFilter = saved.albumFilter ?? ""
        genreFilter = saved.genreFilter ?? ""
        minimumPlays = saved.minimumPlays ?? 0
    }

    private func snapshot(id: UUID, name: String) -> SavedSmartCollection {
        SavedSmartCollection(id: id, name: name, rule: ruleName, favoriteOnly: favoriteOnly,
                             downloadedOnly: downloadedOnly, sort: sortName, query: query,
                             artistFilter: artistFilter, albumFilter: albumFilter, genreFilter: genreFilter,
                             minimumPlays: minimumPlays)
    }

    private func saveNew() {
        let clean = saveName.trimmingCharacters(in: .whitespacesAndNewlines)
        let saved = snapshot(id: UUID(), name: clean)
        if library.putSmartCollection(saved) { selectedID = saved.id; message = "Đã lưu bộ quy tắc." }
        else { message = "Không thể lưu: tên, từ khóa hoặc quy tắc không hợp lệ, hoặc đã đủ 100 bộ." }
    }

    private func overwrite() {
        guard let id = selectedID, let existing = library.smartCollections.first(where: { $0.id == id }) else {
            message = "Bộ quy tắc không còn tồn tại."; return
        }
        if library.putSmartCollection(snapshot(id: id, name: existing.name)) { message = "Đã cập nhật bộ quy tắc." }
        else { message = "Không thể lưu quy tắc hoặc từ khóa không hợp lệ." }
    }
}
