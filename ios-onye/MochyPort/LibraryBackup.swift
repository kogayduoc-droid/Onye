import Foundation
import SwiftUI
import UniformTypeIdentifiers

struct LibraryBackup: Codable {
    let version: Int
    let playlists: [LocalPlaylist]
    let favorites: [String]
    let recentIDs: [String]
    let offlineInfo: [String: OfflineTrackInfo]
    let lyrics: [String: String]
    let lyricOffsets: [String: Double]
    var trackOverrides: [String: TrackOverride]? = nil
    var playCounts: [String: Int]? = nil
    var lastListens: [String: Double]? = nil
    var bookmarks: [String: Double]? = nil
    var smartCollections: [SavedSmartCollection]? = nil
    var playbackPreferences: PlaybackPreferencesBackup? = nil
    var podcastProgress: [String: Double]? = nil
    var downloadQuotaGiB: Int? = nil
    var namedSessions: [NamedPlaybackSession]? = nil

    func isValid() -> Bool {
        guard version == 1, playlists.count <= PlaylistPolicy.maximumPlaylists, favorites.count <= 50_000,
              recentIDs.count <= 100, offlineInfo.count <= 50_000,
              lyrics.count <= 10_000, lyricOffsets.count <= 10_000 else { return false }
        let ids = playlists.map(\.id)
        guard Set(ids).count == ids.count else { return false }
        guard playlists.allSatisfy({ !$0.name.isEmpty && $0.name.count <= PlaylistPolicy.maximumNameCharacters && PlaylistCoverStyle.valid($0.coverStyle) && $0.trackIDs.count <= PlaylistPolicy.maximumTracks && Set($0.trackIDs).count == $0.trackIDs.count && $0.trackIDs.allSatisfy { !$0.isEmpty && $0.utf8.count <= PlaylistPolicy.maximumTrackIDBytes } }) else { return false }
        guard Set(recentIDs).count == recentIDs.count else { return false }
        guard favorites.allSatisfy({ $0.utf8.count <= 2_000 }), recentIDs.allSatisfy({ $0.utf8.count <= 2_000 }) else { return false }
        guard offlineInfo.allSatisfy({ $0.key.utf8.count <= 2_000 && $0.value.title.utf8.count <= 2_000 && ($0.value.artist?.utf8.count ?? 0) <= 2_000 && ($0.value.album?.utf8.count ?? 0) <= 2_000 && ($0.value.sourceKey?.utf8.count ?? 0) <= 2_000 && ($0.value.genre?.utf8.count ?? 0) <= 2_000 }) else { return false }
        guard lyrics.allSatisfy({ $0.key.hasPrefix("onye.lrc.") && !$0.key.hasPrefix("onye.lrc.offset.") && $0.key.utf8.count <= 4_000 && $0.value.utf8.count <= 1_000_000 }) else { return false }
        if let overrides = trackOverrides {
            guard overrides.count <= 50_000, overrides.allSatisfy({ !$0.key.isEmpty && $0.key.utf8.count <= 2_000 && $0.value.isValid }) else { return false }
        }
        if let counts = playCounts, !LocalPlayCounts.valid(counts) { return false }
        if let times = lastListens, !LocalLastListens.valid(times) { return false }
        if let bookmarks = bookmarks, !LocalBookmarks.valid(bookmarks) { return false }
        if let smartCollections = smartCollections, !SavedSmartCollectionPolicy.valid(smartCollections) { return false }
        if let preferences = playbackPreferences, !preferences.isValid { return false }
        if let progress = podcastProgress, !PodcastProgress.valid(progress) { return false }
        if let quota = downloadQuotaGiB, !DownloadQuota.valid(quota) { return false }
        if let sessions = namedSessions {
            guard NamedPlaybackSessions.valid(sessions), let data = try? JSONEncoder().encode(sessions), data.count <= NamedPlaybackSessions.maximumDataBytes else { return false }
        }
        guard lyricOffsets.allSatisfy({ $0.key.hasPrefix("onye.lrc.offset.") && $0.key.utf8.count <= 4_000 && $0.value.isFinite && (-30...30).contains($0.value) }) else { return false }
        return true
    }
}

struct LibraryBackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

struct LibraryBackupView: View {
    @EnvironmentObject private var library: LocalLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var document = LibraryBackupDocument(data: Data())
    @State private var exporting = false
    @State private var importing = false
    @State private var isReading = false
    @State private var pending: LibraryBackup?
    @State private var webDAVBackup: LibraryBackup?
    @State private var showWebDAV = false
    @State private var undo = RestoreUndoBuffer()
    @State private var confirmUndo = false
    @State private var message: String?
    @State private var storageProblems: [String] = []
    @State private var confirmRawExport = false
    @State private var exportingRaw = false
    @State private var rawDocument = RawStorageArchiveDocument(data: Data())

    var body: some View { NavigationStack { restoreContent } }

    private var backupForm: some View {
            Form {
                Section("Sao lưu dữ liệu") {
                    Text("Gồm playlist, các phiên đặt tên, danh sách động đã lưu, giới hạn dung lượng bản tải, một số cài đặt phát, vị trí podcast, yêu thích, lịch sử, thống kê lượt nghe và thời điểm ghi lượt nghe gần nhất, thông tin tùy chỉnh, dấu vị trí, bài tải và lời đã lưu. Không gồm tệp nhạc, mật khẩu, token hay hàng đợi máy chủ.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Button("Kiểm tra dữ liệu lưu hiện tại") {
                        storageProblems = BackupStorageAudit.problems(defaults: UserDefaults.standard)
                        message = storageProblems.isEmpty ? "Không phát hiện dữ liệu sai kiểu hoặc không hợp lệ trong các nhóm được kiểm tra. Không xác nhận tệp nhạc hay nội dung chính xác." : "Không thể tạo backup/hoàn tác an toàn. Nhóm dữ liệu có thể hỏng hoặc sai kiểu: " + storageProblems.joined(separator: ", ") + ". Chưa sửa hay xóa dữ liệu."
                    }
                    Button("Xuất dữ liệu thô để kiểm tra") { confirmRawExport = true }
                    Text("Tệp plist thô không phải backup để khôi phục tự động, không mã hóa; chỉ chứa các nhóm thư viện và lời được liệt kê, không xuất khóa đăng nhập hay Keychain. Nội dung người dùng nhập vẫn có thể chứa thông tin riêng tư.")
                        .font(.caption).foregroundStyle(.secondary)
                    Button("WebDAV · thử nghiệm") { showWebDAV = true }
                    Button("Xuất bản sao lưu JSON") {
                        do {
                            document = LibraryBackupDocument(data: try library.makeBackup())
                            exporting = true
                        } catch {
                            storageProblems = BackupStorageAudit.problems(defaults: UserDefaults.standard)
                            message = storageProblems.isEmpty ? "Không thể tạo bản sao lưu. Kiểm tra giới hạn và dữ liệu hiện tại." : "Không thể tạo backup an toàn; dữ liệu có thể hỏng hoặc sai kiểu: " + storageProblems.joined(separator: ", ") + ". Chưa sửa hay xóa dữ liệu."
                        }
                    }
                }
                Section("Khôi phục") {
                    Text("Khôi phục thay thế dữ liệu danh sách, các phiên đặt tên (nếu có), các danh sách động, vị trí podcast và cài đặt phát đã lưu (nếu bản sao có các mục này), thống kê lượt nghe, dấu vị trí, thông tin tùy chỉnh và lời hiện tại. Trường tùy chọn không có trong bản sao cũ được giữ nguyên; trường có mặt nhưng rỗng sẽ xóa dữ liệu tương ứng. Tệp nhạc không bị xóa; hãy nhập lại tệp với cùng tên để liên kết.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Button(isReading ? "Đang đọc…" : "Chọn bản sao lưu") { importing = true }.disabled(isReading)
                    if undo.canUndo {
                        Button("Hoàn tác lần khôi phục gần nhất") { confirmUndo = true }
                        Text("Bản hoàn tác chỉ giữ trong bộ nhớ khi màn hình này còn mở, không gồm tệp nhạc.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                Section {
                    Text("Nếu bản sao có cài đặt phát, app sẽ tạm dừng trước khi áp dụng; âm lượng player và tốc độ có thể thay đổi. Không sao lưu cài đặt đăng nhập, scrobble hoặc hạn chế mạng.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Text("Bản sao JSON không được mã hóa, có thể chứa tên bài hát và lời; chỉ chia sẻ với người bạn tin cậy.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Sao lưu thư viện")
            .toolbar { Button("Đóng") { dismiss() } }
    }

    private var exportContent: some View {
        backupForm
            .sheet(isPresented: $showWebDAV, onDismiss: {
                if let backup = webDAVBackup { webDAVBackup = nil; pending = backup }
            }) { WebDAVBackupView(downloadedBackup: $webDAVBackup).environmentObject(library) }
            .confirmationDialog("Xuất dữ liệu thô?", isPresented: $confirmRawExport, titleVisibility: .visible) {
                Button("Tạo tệp dữ liệu thô") {
                    do { rawDocument = RawStorageArchiveDocument(data: try RawStorageArchive.make(defaults: UserDefaults.standard)); exportingRaw = true }
                    catch { message = "Không tạo được tệp thô: dữ liệu vượt 10 MB, quá phức tạp hoặc sai định dạng property list. Không dữ liệu nào bị sửa." }
                }
                Button("Hủy", role: .cancel) { }
            } message: { Text("Tệp không mã hóa, có thể chứa tên bài, playlist và lời. Chỉ chia sẻ với người tin cậy. Đây không phải bản sao có thể khôi phục trực tiếp trong Onye.") }
            .fileExporter(isPresented: $exportingRaw, document: rawDocument, contentType: .binaryPropertyList, defaultFilename: "onye-du-lieu-tho.plist") { result in
                if case .failure = result { message = "Không thể xuất tệp dữ liệu thô." }
            }
            .fileExporter(isPresented: $exporting, document: document, contentType: .json, defaultFilename: "onye-library-backup") { result in
                if case .failure = result { message = "Không thể xuất bản sao lưu." }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json], allowsMultipleSelection: false) { result in
                do {
                    guard let url = try result.get().first else { return }
                    isReading = true
                    Task {
                        defer { isReading = false }
                        do {
                            pending = try await Task.detached(priority: .userInitiated) { try BackupFileReader.read(url) }.value
                        } catch BoundedFileReader.Failure.tooLarge {
                            message = "Tệp lớn hơn 10 MB."
                        } catch BackupFileReader.Failure.empty {
                            message = "Tệp trống."
                        } catch BackupFileReader.Failure.invalid {
                            message = "Bản sao lưu không hợp lệ hoặc không được hỗ trợ."
                        } catch { message = "Không thể đọc bản sao lưu JSON." }
                    }
                } catch { message = "Không thể chọn bản sao lưu." }
            }
    }

    private var restoreContent: some View {
        exportContent
            .confirmationDialog("Thay thế dữ liệu hiện tại?", isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }), titleVisibility: .visible) {
                if let backup = pending {
                    Button("Khôi phục và thay thế", role: .destructive) {
                        do {
                            guard LibraryOperationPolicy.canRestore(isImporting: library.isImporting, isDownloading: library.isDownloading, isBulkDownloading: library.isBulkDownloading) else {
                                pending = nil
                                message = "Hãy đợi hoặc hủy việc nhập, tải bài hoặc lô tải trước khi khôi phục."
                                return
                            }
                            // Chỉ thay thế sau khi đã lưu được bản dữ liệu hiện tại để hoàn tác.
                            try undo.save(library.makeBackup())
                            library.restoreBackup(backup)
                            pending = nil
                            message = "Đã khôi phục dữ liệu. Tệp nhạc không được khôi phục từ bản sao này."
                        } catch {
                            pending = nil
                            storageProblems = BackupStorageAudit.problems(defaults: UserDefaults.standard)
                            message = storageProblems.isEmpty ? "Không thể lưu bản hoàn tác tạm; dữ liệu chưa bị thay thế. Hãy kiểm tra kích thước và tính hợp lệ của thư viện hiện tại." : "Không thể lưu hoàn tác an toàn; dữ liệu có thể hỏng hoặc sai kiểu: " + storageProblems.joined(separator: ", ") + ". Chưa thay thế dữ liệu."
                        }
                    }
                }
                Button("Hủy", role: .cancel) { pending = nil }
            } message: {
                if let backup = pending {
                    Text(restorePreviewText(backup))
                }
            }
            .confirmationDialog("Hoàn tác khôi phục?", isPresented: $confirmUndo, titleVisibility: .visible) {
                Button("Hoàn tác và thay thế", role: .destructive) {
                    do {
                        guard LibraryOperationPolicy.canRestore(isImporting: library.isImporting, isDownloading: library.isDownloading, isBulkDownloading: library.isBulkDownloading) else {
                            message = "Hãy đợi hoặc hủy việc nhập, tải bài hoặc lô tải trước khi hoàn tác."
                            return
                        }
                        guard let original = try undo.backup() else { return }
                        library.restoreBackup(original)
                        undo.clear()
                        message = "Đã khôi phục dữ liệu trước lần nhập gần nhất. Tệp nhạc không thay đổi."
                    } catch { message = "Không thể đọc bản hoàn tác tạm; dữ liệu chưa bị thay thế." }
                }
                Button("Hủy", role: .cancel) { }
            } message: {
                Text("Playlist, phiên đặt tên, yêu thích, lịch sử, thống kê, thông tin bài tải, lời, vị trí podcast, giới hạn bản tải, cài đặt phát và thông tin tùy chỉnh đã thay đổi sau lần khôi phục sẽ bị thay thế. Phát nhạc sẽ được tạm dừng trước khi áp dụng cài đặt. Tệp nhạc không thay đổi. Chỉ hoàn tác được khi màn hình này còn mở.")
            }
            .alert("Sao lưu thư viện", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("Đóng", role: .cancel) { message = nil }
            } message: { Text(message ?? "") }
    }
    private func restorePreviewText(_ backup: LibraryBackup) -> String {
        let preview = BackupRestorePreview.make(from: backup, availableIDs: Set(library.tracks.map(\.id)))
        let summary = "Bản sao có \(preview.playlists) playlist, \(preview.favorites) yêu thích, \(preview.lyricEntries) mục lời; \(preview.missingLocalFiles) tệp được tham chiếu chưa có trên máy. "
        let playback: String
        if let preferences = backup.playbackPreferences {
            playback = "Cài đặt phát gồm âm lượng \(preferences.volumePercent)% và tốc độ \(preferences.speed)×; ứng dụng sẽ tạm dừng trước khi áp dụng. "
        } else { playback = "Bản sao không có cài đặt phát; giữ nguyên cài đặt hiện tại. " }
        let quota: String
        if let amount = backup.downloadQuotaGiB {
            quota = "Giới hạn bản tải sẽ đặt thành " + (amount == 0 ? "không giới hạn. " : "\(amount) GiB. ")
        } else { quota = "Không có giới hạn bản tải trong bản sao; giữ mức hiện tại. " }
        return summary + playback + quota + "Các trường tùy chọn chỉ thay thế nếu có trong bản sao; trường rỗng sẽ xóa dữ liệu tương ứng. Tệp nhạc không bị xóa."
    }

}
