import AVFoundation
import SwiftUI

/// Chỉ đọc khi yêu cầu; ảnh chụp theo danh sách tệp, không lưu metadata vào playlist.
struct PlaylistDurationSummaryView: View {
    let tracks: [Track]
    let missingCount: Int
    let conflictCount: Int
    var title = "Thời lượng playlist"
    var scopeDescription = "Chỉ tính bài có trên máy, tối đa 1.000 bài đầu; không phụ thuộc tìm kiếm. Kết quả là ảnh chụp, không gồm bài thiếu hoặc trùng định danh và có thể thay đổi nếu tệp đổi."
    var showPlaylistExclusions = true
    @State private var summary: PlaylistDurationSummary?
    @State private var loading = false
    @State private var processed = 0
    @State private var totalToRead = 0
    @State private var task: Task<Void, Never>?
    @State private var generation = UUID()

    var body: some View {
        let urls = tracks.map(\.url)
        Section(title) {
            if loading {
                ProgressView(value: Double(processed), total: Double(max(1, totalToRead))) {
                    Text("Đang đọc thời lượng: \(processed)/\(totalToRead)")
                }
            }
            if let result = summary {
                LabeledContent("Tổng thời lượng đã đọc", value: result.label)
                Text("Đã đọc \(result.known) bài; không đọc được \(result.unknown); chưa đọc do giới hạn \(max(0, tracks.count - PlaylistDurationSummary.maximumTracks)).")
                    .font(.caption).foregroundStyle(.secondary)
                if showPlaylistExclusions {
                    Text("Thiếu tệp: \(missingCount); trùng định danh: \(conflictCount).")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Button(loading ? "Hủy đọc" : (summary == nil ? "Tính thời lượng" : "Tính lại thời lượng")) {
                if loading { cancel() } else { calculate(urls) }
            }.disabled(tracks.isEmpty && !loading)
            Text(scopeDescription)
                .font(.caption).foregroundStyle(.secondary)
        }
        .onChange(of: urls) { _ in cancel() }
        .onChange(of: missingCount) { _ in cancel() }
        .onChange(of: conflictCount) { _ in cancel() }
        .onDisappear { cancel() }
    }

    @MainActor private func calculate(_ urls: [URL]) {
        cancel()
        let id = UUID()
        generation = id
        loading = true
        totalToRead = min(urls.count, PlaylistDurationSummary.maximumTracks)
        task = Task {
            var result = PlaylistDurationSummary()
            for url in urls.prefix(PlaylistDurationSummary.maximumTracks) {
                guard !Task.isCancelled, generation == id else { return }
                if url.isFileURL {
                    let asset = AVURLAsset(url: url)
                    let seconds = try? await asset.load(.duration).seconds
                    guard !Task.isCancelled, generation == id else { return }
                    result.add(seconds)
                } else {
                    result.add(nil)
                }
                processed = result.processed
            }
            guard !Task.isCancelled, generation == id else { return }
            summary = result
            loading = false
            task = nil
        }
    }

    @MainActor private func cancel() {
        generation = UUID()
        task?.cancel()
        task = nil
        loading = false
        processed = 0
        totalToRead = 0
        summary = nil
    }
}
