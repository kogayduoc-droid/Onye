import Foundation
import SwiftUI

struct OfflineStorageSummary {
    let bytes: Int64
    let unreadableCount: Int

    static func summarize(_ sizes: [Int64?]) -> OfflineStorageSummary {
        var total: Int64 = 0
        var unreadable = 0
        for size in sizes {
            guard let size = size, size >= 0 else { unreadable += 1; continue }
            let (sum, overflow) = total.addingReportingOverflow(size)
            if overflow { unreadable += 1 } else { total = sum }
        }
        return OfflineStorageSummary(bytes: total, unreadableCount: unreadable)
    }
}

enum StorageSort: String, CaseIterable, Identifiable {
    case name = "Tên bài", largest = "Dung lượng lớn trước", smallest = "Dung lượng nhỏ trước"
    var id: String { rawValue }
}

struct StorageSortKey {
    let id: String
    let title: String
    let size: Int64?
}

enum StorageSortRules {
    static func less(_ a: StorageSortKey, _ b: StorageSortKey, by order: StorageSort) -> Bool {
        if order != .name {
            let left = a.size.flatMap { $0 >= 0 ? $0 : nil }
            let right = b.size.flatMap { $0 >= 0 ? $0 : nil }
            if left == nil && right != nil { return false }
            if left != nil && right == nil { return true }
            if let l = left, let r = right, l != r { return order == .largest ? l > r : l < r }
        }
        let compare = a.title.localizedStandardCompare(b.title)
        if compare != .orderedSame { return compare == .orderedAscending }
        return a.id < b.id
    }
}

private struct OfflineScanKey: Equatable {
    let filenames: [String]
    let refresh: Int
}

struct OfflineStorageView: View {
    @EnvironmentObject private var library: LocalLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var sizes: [String: Int64] = [:]
    @State private var scanComplete = false
    @State private var refresh = 0
    @State private var deleteTarget: AudioDeletionDraft?
    @State private var query = ""
    @State private var sort = StorageSort.name
    @State private var scratchFiles: [ImportScratchFile] = []
    @State private var scratchTruncated = false
    @State private var scratchError = false
    @State private var scratchScanning = false
    @State private var scratchTarget: ImportScratchFile?

    private var downloads: [Track] { library.tracks.filter { library.isDownloadedTrack($0) } }
    private var summary: OfflineStorageSummary { OfflineStorageSummary.summarize(downloads.map { sizes[$0.id] }) }

    var body: some View {
        let allTracks = library.tracks
        let downloaded = downloads
        let downloadedIDs = Set(downloaded.map(\.id))
        let otherTracks = allTracks.filter { !downloadedIDs.contains($0.id) }
        let totalSummary = OfflineStorageSummary.summarize(allTracks.map { sizes[$0.id] })
        let otherSummary = OfflineStorageSummary.summarize(otherTracks.map { sizes[$0.id] })
        let needle = LibrarySearch.normalized(query)
        let songs = downloaded.filter {
            PlaylistPolicy.matchesSearch(needle: needle, title: library.displayTitle($0), artist: library.displayArtist($0), album: library.displayAlbum($0), filename: $0.id)
        }.sorted {
            StorageSortRules.less(StorageSortKey(id: $0.id, title: library.displayTitle($0), size: sizes[$0.id]),
                                  StorageSortKey(id: $1.id, title: library.displayTitle($1), size: sizes[$1.id]), by: sort)
        }
        let key = OfflineScanKey(filenames: allTracks.map(\.id), refresh: refresh)
        NavigationStack {
            List {
                Section("Dung lượng bản tải") {
                    if scanComplete {
                        Text("Bản tải nhận diện: \(downloaded.count) bài · \(ByteCountFormatter.string(fromByteCount: summary.bytes, countStyle: .file))")
                        Text("Nhạc cục bộ khác: \(otherTracks.count) bài · \(ByteCountFormatter.string(fromByteCount: otherSummary.bytes, countStyle: .file))")
                        Text("Tổng nhạc cục bộ: \(allTracks.count) bài · \(ByteCountFormatter.string(fromByteCount: totalSummary.bytes, countStyle: .file))")
                        if totalSummary.unreadableCount > 0 {
                            Text("Không đọc được dung lượng của \(totalSummary.unreadableCount) bài; tổng chỉ tính các bài đọc được.")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                    } else { ProgressView("Đang tính dung lượng…") }
                    Text("Phân loại bản tải dựa trên metadata Onye; bản tải không còn metadata sẽ nằm trong nhóm khác. Không tính cache, ảnh bìa, tệp tạm hoặc dữ liệu ứng dụng khác.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Button("Tính lại dung lượng") { refresh &+= 1 }
                }
                Section("Tệp nhập dở có thể còn sót") {
                    Text("Chỉ liệt kê tệp .import- có mã UUID, không thay đổi ít nhất 7 ngày. Có thể là dữ liệu của bạn, không chắc là tệp nhập dở. Không tự xóa; kiểm tra kỹ trước khi xóa vĩnh viễn.")
                        .font(.footnote).foregroundStyle(.secondary)
                    if library.isImporting { Text("Chờ quá trình nhập kết thúc để kiểm tra.").foregroundStyle(.secondary) }
                    else if scratchScanning { ProgressView("Đang kiểm tra tệp…") }
                    else if scratchError { Text("Không quét được tệp; hãy tính lại.").foregroundStyle(.secondary) }
                    else if scratchFiles.isEmpty { Text("Không thấy tệp phù hợp.").foregroundStyle(.secondary) }
                    if scratchTruncated { Text("Chỉ hiện tối đa 100 tệp; tính lại sau khi xử lý.").font(.caption) }
                    ForEach(scratchFiles) { item in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(item.name).font(.caption).textSelection(.enabled)
                                Text("\(ByteCountFormatter.string(fromByteCount: item.size, countStyle: .file)) · sửa \(item.modified.formatted(date: .abbreviated, time: .shortened))")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button(role: .destructive) { scratchTarget = item } label: { Image(systemName: "trash") }
                                .disabled(library.isImporting).accessibilityLabel("Xóa tệp \(item.name)")
                        }
                    }
                }
                Section("Bài đã tải") {
                    Picker("Sắp xếp", selection: $sort) {
                        ForEach(StorageSort.allCases) { item in Text(item.rawValue).tag(item) }
                    }
                    if downloaded.isEmpty { Text("Chưa có bản tải được nhận diện.").foregroundStyle(.secondary) }
                    else if songs.isEmpty { Text("Không tìm thấy bản tải phù hợp.").foregroundStyle(.secondary) }
                    ForEach(songs) { track in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(library.displayTitle(track))
                                Text(library.displayArtist(track)).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if let size = sizes[track.id] {
                                Text(ByteCountFormatter.string(fromByteCount: size, countStyle: .file))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Button(role: .destructive) { deleteTarget = library.audioDeletionDraft(track) } label: { Image(systemName: "trash") }
                                .accessibilityLabel("Xóa bản tải \(library.displayTitle(track))")
                        }
                    }
                }
            }
            .searchable(text: $query, prompt: "Tìm bản tải")
            .navigationTitle("Quản lý bản tải")
            .toolbar { Button("Đóng") { dismiss() } }
            .task(id: key) {
                scanComplete = false
                sizes = [:]
                let files = allTracks.map { ($0.id, $0.url) }
                let result = await Task.detached(priority: .utility) { () -> [String: Int64] in
                    var found: [String: Int64] = [:]
                    for (id, url) in files {
                        guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                              values.isRegularFile == true, let size = values.fileSize, size >= 0 else { continue }
                        found[id] = Int64(size)
                    }
                    return found
                }.value
                guard !Task.isCancelled else { return }
                sizes = result
                scanComplete = true
            }
            .task(id: "\(refresh)-\(library.isImporting)") {
                scratchFiles = []; scratchError = false; scratchTruncated = false; scratchScanning = false
                guard !library.isImporting else { return }
                scratchScanning = true
                let directory = library.importScratchDirectory
                let result = await Task.detached(priority: .utility) {
                    try? ImportScratchFiles.scan(directory: directory)
                }.value
                guard !Task.isCancelled, !library.isImporting else { return }
                scratchScanning = false
                if let result = result { scratchFiles = result.files; scratchTruncated = result.truncated }
                else { scratchError = true }
            }
            .confirmationDialog("Xóa tệp này vĩnh viễn?", isPresented: Binding(get: { scratchTarget != nil }, set: { if !$0 { scratchTarget = nil } }), titleVisibility: .visible) {
                if let item = scratchTarget {
                    Button("Xóa tệp", role: .destructive) {
                        guard !library.isImporting else { scratchTarget = nil; return }
                        do { try ImportScratchFiles.remove(item, directory: library.importScratchDirectory) }
                        catch { library.errorMessage = "Không xóa được: tệp đã thay đổi hoặc không còn truy cập được. Hãy tính lại." }
                        scratchTarget = nil; refresh &+= 1
                    }
                }
                Button("Hủy", role: .cancel) { scratchTarget = nil }
            } message: {
                Text("\(scratchTarget?.name ?? "") có thể là dữ liệu của bạn. Xóa không thể hoàn tác và không khôi phục được từ bản sao JSON.")
            }
            .confirmationDialog("Xóa bản tải?", isPresented: Binding(get: { deleteTarget != nil }, set: { if !$0 { deleteTarget = nil } }), titleVisibility: .visible) {
                if let draft = deleteTarget {
                    Button("Xóa tệp, giữ playlist và thông tin", role: .destructive) { library.deleteImportedTrack(draft, mode: .fileOnly); deleteTarget = nil }
                    Button("Xóa tệp và dữ liệu liên quan", role: .destructive) { library.deleteImportedTrack(draft, mode: .fileAndAssociatedData); deleteTarget = nil }
                }
                Button("Hủy", role: .cancel) { deleteTarget = nil }
            } message: {
                if let draft = deleteTarget {
                    Text("Xóa ‘\(library.displayTitle(draft.track))’ · \(draft.snapshot.url.lastPathComponent) · \(ByteCountFormatter.string(fromByteCount: Int64(draft.snapshot.size), countStyle: .file)). " + AudioDeletionImpactPolicy.description(draft.impact) + " Cả hai lựa chọn xóa tệp và thông tin nhận diện bản tải, không xóa bài trên máy chủ. Có thể giữ hoặc xóa thêm playlist, lời, dấu và thống kê; dữ liệu giữ lại gắn theo tên tệp và có thể ghép nhầm nếu nhập bài khác cùng tên. Không thể hoàn tác.")
                }
            }
            .alert("Lỗi", isPresented: Binding(get: { library.errorMessage != nil }, set: { if !$0 { library.errorMessage = nil } })) {
                Button("Đóng", role: .cancel) { library.errorMessage = nil }
            } message: { Text(library.errorMessage ?? "") }
        }
    }
}
