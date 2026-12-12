import SwiftUI

struct RecentSearchTracksView: View {
    @EnvironmentObject private var library: LocalLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var expectedClear: [String]?
    @State private var expectedGroupsClear: [RecentSearchGroup]?
    @State private var groupEnableConfirm = false
    @State private var groupDisableExpected: [RecentSearchGroup]?
    @State private var groupDiscardSnapshot: Data?
    @State private var message: String?
    @State private var enableConfirm = false
    @State private var disableExpected: [String]?
    @State private var discardSnapshot: Data?

    var body: some View {
        let songs = library.localIndex.unique
        let artists = Set(library.localArtistGroups().map(\.id))
        let albums = Set(library.localAlbumGroups().map(\.id))
        NavigationStack {
            List {
                Section {
                    Text("Tối đa 30 bài cục bộ đã mở từ kết quả có từ khóa. Mặc định chỉ giữ trong phiên. Có thể tự bật lưu tên tệp trên thiết bị; không lưu câu tìm hay URL. Tên tệp trùng có thể liên kết nhầm.")
                        .font(.footnote).foregroundStyle(.secondary)
                    switch library.recentSearchStorageState {
                    case .session:
                        Text("Chế độ: chỉ trong phiên").font(.caption).foregroundStyle(.secondary)
                        Button("Lưu danh sách qua các lần mở ứng dụng") { enableConfirm = true }
                    case .saved:
                        Text("Chế độ: lưu trên thiết bị; không có trong backup JSON").font(.caption).foregroundStyle(.secondary)
                        Button("Ngừng lưu trên thiết bị") { disableExpected = library.recentSearchTrackIDs }
                    case .invalid:
                        Text("Dữ liệu lưu bị sai định dạng hoặc đã thay đổi bên ngoài. Không tự ghi đè; phiên này vẫn có thể dùng danh sách tạm.")
                            .font(.footnote).foregroundStyle(.orange)
                        Button("Kiểm tra lại bản lưu bài hát") {
                            if !library.resumeRecentSearchSessionIfAbsent() { message = "Bản lưu vẫn tồn tại; chưa thay đổi. Có thể xem xét xóa dữ liệu lưu cũ." }
                        }
                        Button("Xem xét xóa dữ liệu lưu cũ", role: .destructive) {
                            if let snapshot = RecentSearchStorage.storedSnapshot(.standard) { discardSnapshot = snapshot }
                            else { message = "Không thể chụp dữ liệu lưu cũ an toàn; chưa xóa." }
                        }
                    }
                    Button("Xóa danh sách bài hát", role: .destructive) { expectedClear = library.recentSearchTrackIDs }
                        .disabled(library.recentSearchTrackIDs.isEmpty)
                }
                Section("Album, nghệ sĩ và playlist") {
                    Text("Ghi khi mở kết quả album/nghệ sĩ/playlist từ tìm kiếm cục bộ; tối đa 30 nhóm riêng với danh sách bài. Mặc định chỉ trong RAM, tùy chọn lưu bên dưới độc lập với lưu bài hát. Metadata đổi có thể khiến mục không còn khớp.")
                        .font(.footnote).foregroundStyle(.secondary)
                    switch library.recentSearchGroupStorageState {
                    case .session:
                        Text("Nhóm: chỉ trong phiên").font(.caption).foregroundStyle(.secondary)
                        Button("Lưu nhóm qua các lần mở ứng dụng") { groupEnableConfirm = true }
                    case .saved:
                        Text("Nhóm: lưu trên thiết bị; không có trong backup JSON").font(.caption).foregroundStyle(.secondary)
                        Button("Ngừng lưu nhóm trên thiết bị") { groupDisableExpected = library.recentSearchGroups }
                    case .invalid:
                        Text("Dữ liệu lưu nhóm sai định dạng hoặc đã thay đổi; không tự ghi đè.")
                            .font(.footnote).foregroundStyle(.orange)
                        Button("Kiểm tra lại bản lưu nhóm") {
                            if !library.resumeRecentSearchGroupSessionIfAbsent() { message = "Bản lưu nhóm vẫn tồn tại; chưa thay đổi. Có thể xem xét xóa dữ liệu nhóm lưu cũ." }
                        }
                        Button("Xem xét xóa dữ liệu nhóm lưu cũ", role: .destructive) {
                            if let snapshot = RecentSearchGroupStorage.storedSnapshot(.standard) { groupDiscardSnapshot = snapshot }
                            else { message = "Không thể chụp dữ liệu nhóm lưu cũ an toàn; chưa xóa." }
                        }
                    }
                    Button("Xóa các nhóm gần đây", role: .destructive) { expectedGroupsClear = library.recentSearchGroups }
                        .disabled(library.recentSearchGroups.isEmpty)
                    if library.recentSearchGroups.isEmpty { Text("Chưa mở album, nghệ sĩ hoặc playlist từ kết quả tìm.").foregroundStyle(.secondary) }
                    ForEach(library.recentSearchGroups, id: \.self) { group in
                        HStack {
                            switch group {
                            case .artist(let key):
                                if artists.contains(key) {
                                    NavigationLink { LocalArtistDetail(key: key) } label: {
                                        VStack(alignment: .leading) { Text(group.title); Text(group.subtitle).font(.caption).foregroundStyle(.secondary) }
                                    }
                                } else {
                                    VStack(alignment: .leading) { Text(group.title); Text(group.subtitle + " · Không còn khớp").font(.caption).foregroundStyle(.secondary) }
                                }
                            case .album(let key):
                                if albums.contains(key) {
                                    NavigationLink { LocalAlbumDetail(key: key) } label: {
                                        VStack(alignment: .leading) { Text(group.title); Text(group.subtitle).font(.caption).foregroundStyle(.secondary) }
                                    }
                                } else {
                                    VStack(alignment: .leading) { Text(group.title); Text(group.subtitle + " · Không còn khớp").font(.caption).foregroundStyle(.secondary) }
                                }
                            case .playlist(let id):
                                if let playlist = library.playlists.first(where: { $0.id == id }) {
                                    NavigationLink { PlaylistDetailView(playlistID: id) } label: {
                                        VStack(alignment: .leading) { Text(playlist.name); Text(group.subtitle).font(.caption).foregroundStyle(.secondary) }
                                    }
                                } else {
                                    VStack(alignment: .leading) { Text("Playlist không còn"); Text(id.uuidString).font(.caption).foregroundStyle(.secondary) }
                                }
                            }
                            Spacer()
                            Button(role: .destructive) {
                                if !library.removeRecentSearchGroup(group) { message = "Dữ liệu nhóm đã thay đổi; chưa gỡ. Kiểm tra trạng thái lưu." }
                            } label: { Image(systemName: "xmark.circle") }
                                .buttonStyle(.borderless).accessibilityLabel("Gỡ \(group.title) khỏi danh sách")
                        }
                    }
                }
                Section("Bài hát") {
                if library.recentSearchTrackIDs.isEmpty { Text("Chưa có bài đã mở từ kết quả tìm.").foregroundStyle(.secondary) }
                ForEach(library.recentSearchTrackIDs, id: \.self) { id in
                    HStack {
                        if let track = songs[id] {
                            Button {
                                if library.openRecentSearchTrack(id) { dismiss() }
                                else { message = "Tệp không còn khả dụng. Hãy kiểm tra hoặc làm mới thư viện." }
                            } label: {
                                VStack(alignment: .leading) {
                                    Text(library.displayTitle(track)).foregroundStyle(.primary)
                                    Text(library.displayArtist(track) + " · " + id).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                }
                            }
                        } else {
                            VStack(alignment: .leading) {
                                Text(id)
                                Text("Tệp thiếu hoặc trùng định danh").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        Button(role: .destructive) {
                            if !library.removeRecentSearchTrack(id) { message = "Dữ liệu lưu đã thay đổi; chưa gỡ. Kiểm tra thông báo lưu trữ." }
                        } label: { Image(systemName: "xmark.circle") }
                            .buttonStyle(.borderless).accessibilityLabel("Gỡ \(id) khỏi danh sách")
                    }
                }
                }
            }
            .navigationTitle("Đã mở khi tìm")
            .toolbar { Button("Đóng") { dismiss() } }
            .confirmationDialog("Xóa danh sách đã mở khi tìm?", isPresented: Binding(get: { expectedClear != nil }, set: { if !$0 { expectedClear = nil } }), titleVisibility: .visible) {
                if let expected = expectedClear {
                    Button("Xóa danh sách", role: .destructive) {
                        if !library.clearRecentSearchTracks(expected: expected) { message = "Danh sách đã thay đổi; chưa xóa. Hãy thử lại." }
                        expectedClear = nil
                    }
                }
                Button("Hủy", role: .cancel) { expectedClear = nil }
            } message: { Text("Xóa danh sách phiên này và bản lưu nếu đang bật; không xóa bài hát, playlist hay lịch sử nghe. Nếu dữ liệu lưu bị xung đột, bản lưu cũ được giữ.") }
            .confirmationDialog("Xóa các nhóm gần đây?", isPresented: Binding(get: { expectedGroupsClear != nil }, set: { if !$0 { expectedGroupsClear = nil } }), titleVisibility: .visible) {
                if let expected = expectedGroupsClear {
                    Button("Xóa danh sách nhóm", role: .destructive) {
                        if !library.clearRecentSearchGroups(expected: expected) { message = "Danh sách nhóm đã thay đổi; chưa xóa." }
                        expectedGroupsClear = nil
                    }
                }
                Button("Hủy", role: .cancel) { expectedGroupsClear = nil }
            } message: { Text("Xóa danh sách nhóm trong phiên và bản lưu nếu đang bật; không xóa tệp, metadata hay danh sách bài. Nếu dữ liệu lưu xung đột, bản cũ được giữ.") }
            .confirmationDialog("Lưu nhóm trên thiết bị?", isPresented: $groupEnableConfirm, titleVisibility: .visible) {
                Button("Bật lưu nhóm") {
                    if !library.enableRecentSearchGroupStorage() { message = "Dữ liệu nhóm đã thay đổi; chưa bật. Kiểm tra trạng thái lưu." }
                }
                Button("Hủy", role: .cancel) { }
            } message: { Text("Lưu tên album/nghệ sĩ và ID playlist cục bộ qua các lần mở. Không mã hóa riêng, không lưu câu tìm/URL, không nằm trong backup JSON.") }
            .confirmationDialog("Ngừng lưu nhóm?", isPresented: Binding(get: { groupDisableExpected != nil }, set: { if !$0 { groupDisableExpected = nil } }), titleVisibility: .visible) {
                if let expected = groupDisableExpected {
                    Button("Ngừng lưu và xóa bản lưu nhóm", role: .destructive) {
                        if !library.disableRecentSearchGroupStorage(expected: expected) { message = "Dữ liệu nhóm đã thay đổi; chưa xóa bản lưu." }
                        groupDisableExpected = nil
                    }
                }
                Button("Hủy", role: .cancel) { groupDisableExpected = nil }
            } message: { Text("Xóa bản lưu nhóm trên thiết bị, giữ danh sách nhóm trong RAM đến khi ứng dụng kết thúc. Không xóa album, playlist hay nhạc.") }
            .confirmationDialog("Xóa dữ liệu nhóm lưu cũ?", isPresented: Binding(get: { groupDiscardSnapshot != nil }, set: { if !$0 { groupDiscardSnapshot = nil } }), titleVisibility: .visible) {
                if let snapshot = groupDiscardSnapshot {
                    Button("Xóa dữ liệu nhóm lưu cũ", role: .destructive) {
                        if !library.discardInvalidRecentSearchGroupStorage(snapshot) { message = "Dữ liệu nhóm đã thay đổi; chưa xóa." }
                        groupDiscardSnapshot = nil
                    }
                }
                Button("Hủy", role: .cancel) { groupDiscardSnapshot = nil }
            } message: { Text("Không thể hoàn tác. Chỉ xóa dữ liệu nhóm lưu cũ sau khi đối chiếu, giữ danh sách RAM và tệp nhạc.") }
            .confirmationDialog("Lưu danh sách trên thiết bị?", isPresented: $enableConfirm, titleVisibility: .visible) {
                Button("Bật lưu") {
                    if !library.enableRecentSearchStorage() { message = "Dữ liệu lưu đã thay đổi; chưa bật. Kiểm tra thông báo lưu trữ." }
                }
                Button("Hủy", role: .cancel) { }
            } message: { Text("Lưu tối đa 30 tên tệp cục bộ qua các lần mở ứng dụng. Không mã hóa riêng, không lưu câu tìm hoặc URL và không nằm trong backup JSON.") }
            .confirmationDialog("Ngừng lưu trên thiết bị?", isPresented: Binding(get: { disableExpected != nil }, set: { if !$0 { disableExpected = nil } }), titleVisibility: .visible) {
                if let expected = disableExpected {
                    Button("Ngừng lưu và xóa bản lưu", role: .destructive) {
                        if !library.disableRecentSearchStorage(expected: expected) { message = "Dữ liệu lưu hoặc danh sách đã thay đổi; chưa xóa bản lưu." }
                        disableExpected = nil
                    }
                }
                Button("Hủy", role: .cancel) { disableExpected = nil }
            } message: { Text("Xóa bản lưu trên thiết bị, nhưng giữ danh sách trong RAM đến khi thoát ứng dụng. Không xóa nhạc hay lịch sử nghe.") }
            .confirmationDialog("Xóa dữ liệu lưu cũ?", isPresented: Binding(get: { discardSnapshot != nil }, set: { if !$0 { discardSnapshot = nil } }), titleVisibility: .visible) {
                if let snapshot = discardSnapshot {
                    Button("Xóa dữ liệu lưu cũ", role: .destructive) {
                        if !library.discardInvalidRecentSearchStorage(snapshot) { message = "Dữ liệu lưu đã thay đổi; chưa xóa." }
                        discardSnapshot = nil
                    }
                }
                Button("Hủy", role: .cancel) { discardSnapshot = nil }
            } message: { Text("Chỉ xóa dữ liệu lưu cũ của danh sách này, không thể hoàn tác. Danh sách tạm và tệp nhạc được giữ; dữ liệu lưu sẽ được đối chiếu lại trước khi xóa.") }
            .alert("Tìm kiếm", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("Đóng", role: .cancel) { message = nil }
            } message: { Text(message ?? "") }
        }
    }
}
