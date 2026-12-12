import AVFoundation
import SwiftUI

/// Chỉ đọc khi yêu cầu; ảnh chụp theo danh sách tệp, không lưu metadata vào playlist.
struct PlaylistDurationSummaryView: View {
    let tracks: [Track]
    let missingCount: Int
    let conflictCount: Int
    @State private var summary: PlaylistDurationSummary?
    @State private var loading = false
    @State private var task: Task<Void, Never>?
    @State private var generation = UUID()

    var body: some View {
        let urls = tracks.map(\.url)
        Section("Thời lượng playlist") {
            if loading { ProgressView("Đang đọc thời lượng…") }
            if let result = summary {
                LabeledContent("Tổng thời lượng đã đọc", value: result.label)
                Text("Đã đọc \(result.known) bài; không đọc được \(result.unknown); chưa đọc do giới hạn \(max(0, tracks.count - PlaylistDurationSummary.maximumTracks)). Thiếu tệp: \(missingCount); trùng định danh: \(conflictCount).")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Button(loading ? "Hủy đọc" : (summary == nil ? "Tính thời lượng" : "Tính lại thời lượng")) {
                if loading { cancel() } else { calculate(urls) }
            }.disabled(tracks.isEmpty && !loading)
            Text("Chỉ tính bài có trên máy, tối đa 1.000 bài đầu; không phụ thuộc tìm kiếm. Kết quả là ảnh chụp, không gồm bài thiếu hoặc trùng định danh và có thể thay đổi nếu tệp đổi.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .onChange(of: urls) { _ in cancel() }
        .onDisappear { cancel() }
    }

    @MainActor private func calculate(_ urls: [URL]) {
        cancel()
        let id = UUID()
        generation = id
        loading = true
        task = Task {
            var result = PlaylistDurationSummary()
            for url in urls.prefix(PlaylistDurationSummary.maximumTracks) {
                guard !Task.isCancelled else { return }
                guard url.isFileURL else { result.add(nil); continue }
                let asset = AVURLAsset(url: url)
                let seconds = try? await asset.load(.duration).seconds
                guard !Task.isCancelled else { return }
                result.add(seconds)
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
        summary = nil
    }
}
