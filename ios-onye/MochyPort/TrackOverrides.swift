import Foundation
import SwiftUI
import UniformTypeIdentifiers

struct TrackOverride: Codable, Equatable {
    var title: String?
    var artist: String?
    var album: String?
    var genre: String?
    var albumArtist: String? = nil
    var trackNumber: Int? = nil
    var discNumber: Int? = nil
    var replayGain: ReplayGainOverride? = nil

    var hasValues: Bool { [title, artist, album, genre, albumArtist].contains { $0 != nil } || trackNumber != nil || discNumber != nil || (replayGain?.hasValues ?? false) }
    var isValid: Bool {
        [title, artist, album, genre, albumArtist].compactMap { $0 }.allSatisfy {
            $0.count <= 300 && $0.utf8.count <= 2_000 && !$0.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) })
        } && [trackNumber, discNumber].compactMap { $0 }.allSatisfy { (1...9999).contains($0) } && (replayGain?.isValid ?? true)
    }
    static func number(_ text: String) -> Int? {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, clean.utf8.count <= 4, clean.utf8.allSatisfy({ (48...57).contains($0) }),
              let value = Int(clean), (1...9999).contains(value) else { return nil }
        return value
    }
    static func cleaned(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

struct TrackOverrideEditor: View {
    @EnvironmentObject private var library: LocalLibrary
    @Environment(\.dismiss) private var dismiss
    let track: Track
    @State private var title = ""
    @State private var artist = ""
    @State private var album = ""
    @State private var genre = ""
    @State private var albumArtist = ""
    @State private var trackNumber = ""
    @State private var discNumber = ""
    @State private var trackGain = ""
    @State private var trackPeak = ""
    @State private var albumGain = ""
    @State private var albumPeak = ""
    @State private var error: String?
    @State private var importingCover = false
    @State private var readingCover = false
    @State private var confirmRemoveCover = false
    @State private var exportingCover = false
    @State private var exportCoverDocument = CoverExportDocument(data: Data())

    var body: some View {
        NavigationStack {
            Form {
                Section("Tên hiển thị trong Onye") {
                    TextField("Tên bài", text: $title)
                    TextField("Nghệ sĩ", text: $artist)
                    TextField("Album", text: $album)
                    TextField("Thể loại", text: $genre)
                    TextField("Nghệ sĩ album", text: $albumArtist)
                    TextField("Số đĩa (1–9999)", text: $discNumber).keyboardType(.numberPad)
                    TextField("Số bài (1–9999)", text: $trackNumber).keyboardType(.numberPad)
                    Text("Để trống để dùng thông tin từ tệp. Không chỉnh sửa tag hoặc tệp nhạc gốc.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section("ReplayGain tùy chỉnh · thử nghiệm") {
                    TextField("Gain bài (dB)", text: $trackGain).keyboardType(.numbersAndPunctuation)
                    TextField("Peak bài", text: $trackPeak).keyboardType(.numbersAndPunctuation)
                    TextField("Gain album (dB)", text: $albumGain).keyboardType(.numbersAndPunctuation)
                    TextField("Peak album", text: $albumPeak).keyboardType(.numbersAndPunctuation)
                    Text("Để trống dùng tag tệp nếu iOS đọc được. Gain từ −60 đến +60 dB, peak lớn hơn 0 đến 100; dùng dấu chấm thập phân. Chỉ giảm âm, không sửa tệp gốc. Cần bật ReplayGain trong player; với bài đang phát, giá trị mới áp dụng khi mở lại hoặc tạm dừng rồi tiếp tục.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section("Ảnh bìa trong Onye") {
                    Button(readingCover ? "Đang đọc ảnh…" : "Chọn ảnh bìa") { importingCover = true }.disabled(readingCover)
                    if library.hasCoverOverride(track) {
                        Button("Xuất ảnh bìa tùy chọn") {
                            readingCover = true
                            Task {
                                defer { readingCover = false }
                                guard let data = await library.coverOverrideForExport(track) else {
                                    error = "Không thể đọc ảnh bìa tùy chọn; ảnh có thể bị hỏng hoặc bài không còn trên máy."; return
                                }
                                exportCoverDocument = CoverExportDocument(data: data)
                                exportingCover = true
                            }
                        }.disabled(readingCover)
                        Button("Xóa ảnh bìa tùy chọn", role: .destructive) { confirmRemoveCover = true }.disabled(readingCover)
                    }
                    Text("Ảnh chỉ lưu riêng trong Onye, thu nhỏ tối đa 600 px; không sửa tệp gốc và không nằm trong bản sao lưu JSON. Bạn có thể xuất từng ảnh ra Tệp.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section {
                    Button("Xóa thông tin tùy chỉnh", role: .destructive) {
                        if library.setTrackOverride(nil, for: track) { dismiss() }
                        else { error = "Không thể cập nhật bài này." }
                    }.disabled(readingCover)
                }
            }
            .interactiveDismissDisabled(readingCover)
            .navigationTitle("Sửa thông tin bài")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) { Button("Hủy") { dismiss() }.disabled(readingCover) }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Lưu") {
                        let trackIndex = TrackOverride.number(trackNumber)
                        let discIndex = TrackOverride.number(discNumber)
                        guard (TrackOverride.cleaned(trackNumber) == nil || trackIndex != nil),
                              (TrackOverride.cleaned(discNumber) == nil || discIndex != nil) else {
                            error = "Số bài và số đĩa phải là số nguyên từ 1 đến 9999 hoặc để trống."; return
                        }
                        let tg = ReplayGainTags.gain(trackGain), tp = ReplayGainTags.peak(trackPeak)
                        let ag = ReplayGainTags.gain(albumGain), ap = ReplayGainTags.peak(albumPeak)
                        guard (TrackOverride.cleaned(trackGain) == nil || tg != nil),
                              (TrackOverride.cleaned(trackPeak) == nil || tp != nil),
                              (TrackOverride.cleaned(albumGain) == nil || ag != nil),
                              (TrackOverride.cleaned(albumPeak) == nil || ap != nil) else {
                            error = "ReplayGain không hợp lệ. Dùng dấu chấm thập phân, gain −60 đến +60 dB; peak lớn hơn 0 và không quá 100."; return
                        }
                        let gainOverride = ReplayGainOverride(trackGain: tg, trackPeak: tp, albumGain: ag, albumPeak: ap)
                        let edited = TrackOverride(title: TrackOverride.cleaned(title), artist: TrackOverride.cleaned(artist),
                                                   album: TrackOverride.cleaned(album), genre: TrackOverride.cleaned(genre),
                                                   albumArtist: TrackOverride.cleaned(albumArtist), trackNumber: trackIndex, discNumber: discIndex,
                                                   replayGain: gainOverride.hasValues ? gainOverride : nil)
                        guard edited.isValid else { error = "Mỗi trường tối đa 300 ký tự, không chứa ký tự điều khiển."; return }
                        if library.setTrackOverride(edited, for: track) { dismiss() }
                        else { error = "Không thể lưu. Bài có thể đã bị xóa hoặc đã đạt giới hạn." }
                    }.disabled(readingCover)
                }
            }
            .onAppear {
                let saved = library.trackOverrides[track.id]
                title = saved?.title ?? ""; artist = saved?.artist ?? ""
                album = saved?.album ?? ""; genre = saved?.genre ?? ""
                albumArtist = saved?.albumArtist ?? ""
                trackNumber = saved?.trackNumber.map(String.init) ?? ""
                discNumber = saved?.discNumber.map(String.init) ?? ""
                trackGain = saved?.replayGain?.trackGain.map { String($0) } ?? ""
                trackPeak = saved?.replayGain?.trackPeak.map { String($0) } ?? ""
                albumGain = saved?.replayGain?.albumGain.map { String($0) } ?? ""
                albumPeak = saved?.replayGain?.albumPeak.map { String($0) } ?? ""
            }
            .fileImporter(isPresented: $importingCover, allowedContentTypes: [.image], allowsMultipleSelection: false) { result in
                do {
                    guard let url = try result.get().first else { return }
                    readingCover = true
                    Task {
                        defer { readingCover = false }
                        do {
                            let thumbnail = try await Task.detached(priority: .userInitiated) { () throws -> Data in
                                let data = try CoverOverrideStore.readImage(url)
                                guard let image = LocalLibrary.thumbnailJPEG(data), image.count <= CoverOverrideStore.maximumOutputBytes else {
                                    throw CocoaError(.fileReadCorruptFile)
                                }
                                return image
                            }.value
                            guard library.setCoverOverride(thumbnail, for: track) else { error = "Không thể lưu ảnh; bài có thể không còn trên máy."; return }
                        } catch BoundedFileReader.Failure.tooLarge { error = "Ảnh lớn hơn giới hạn 8 MB." }
                        catch { self.error = "Không thể đọc ảnh hoặc định dạng ảnh không được hỗ trợ." }
                    }
                } catch { self.error = "Không thể chọn ảnh." }
            }
            .fileExporter(isPresented: $exportingCover, document: exportCoverDocument, contentType: .jpeg, defaultFilename: "Onye-cover.jpg") { result in
                if case .failure = result { error = "Không thể xuất ảnh bìa." }
                exportCoverDocument = CoverExportDocument(data: Data())
            }
            .confirmationDialog("Xóa ảnh bìa tùy chọn?", isPresented: $confirmRemoveCover, titleVisibility: .visible) {
                Button("Xóa ảnh", role: .destructive) {
                    if !library.removeCoverOverride(for: track) { error = "Không thể xóa ảnh tùy chọn." }
                }
                Button("Hủy", role: .cancel) { }
            } message: { Text("Ảnh tùy chọn trong Onye bị xóa; ảnh gốc trong tệp nhạc không thay đổi.") }
            .alert("Thông tin bài", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("Đóng", role: .cancel) { error = nil }
            } message: { Text(error ?? "") }
        }
    }
}
