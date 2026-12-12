import SwiftUI
import UniformTypeIdentifiers

struct LocalLyricsView: View {
    @EnvironmentObject private var library: LocalLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var importing = false
    @State private var isImportingLyrics = false
    @State private var importTrackID: String?
    @State private var importOriginal: String?
    @State private var onlineOriginal: String?
    @State private var serverOriginal: String?
    @State private var embeddedOriginal: String?
    @State private var embeddedTrackID: String?
    @State private var embeddedCandidates: [EmbeddedLyricsCandidate] = []
    @State private var showEmbeddedCandidates = false
    @State private var replacement: LyricsReplacementDraft?
    @State private var savedTrackID: String?
    @State private var lyrics: [LyricLine] = []
    @State private var message: String?
    @State private var isSearching = false
    @State private var candidates: [LyricsResponse] = []
    @State private var candidateTrackID: String?
    @State private var showCandidates = false
    @State private var serverCandidates: [SubsonicLyricsEnvelope.Entry] = []
    @State private var serverCandidateTrackID: String?
    @State private var showServerCandidates = false
    @State private var shareDraft: LyricsShareDraft?
    @State private var editDraft: LyricsEditorDraft?
    @State private var deleteTrackID: String?
    @State private var exporting = false
    @State private var exportDocument = LyricsExportDocument(data: Data())
    @State private var exportFilename = "lyrics.lrc"
    @State private var exportType = UTType.plainText
    @State private var timingOffset: Double = 0
    @State private var isTimed = true
    @State private var lyricQuery = ""
    @AppStorage("onye.lyrics.autoFollow") private var autoFollow = true
    @AppStorage("onye.lyrics.wordHighlight") private var wordHighlight = true

    private var currentIndex: Int? {
        isTimed ? LRCParser.activeLineID(lyrics, position: library.position + timingOffset) : nil
    }

    private func renderedLine(_ line: LyricLine) -> Text {
        guard wordHighlight, isTimed, line.id == currentIndex, !line.words.isEmpty else {
            return Text(line.text).foregroundColor(!isTimed || line.id == currentIndex ? .primary : .secondary.opacity(0.5))
        }
        let time = library.position + timingOffset
        return line.words.reduce(Text("")) { result, word in
            result + Text(word.text).foregroundColor(word.time <= time ? .primary : .secondary.opacity(0.5))
        }
    }

    var body: some View {
        let needle = LibrarySearch.normalized(lyricQuery)
        let displayed = lyrics.filter { LibrarySearch.matches(needle: needle, fields: [$0.text]) }
        NavigationStack {
            Group {
                if lyrics.isEmpty {
                    VStack(spacing: 16) {
                        Image(systemName: "quote.bubble").font(.largeTitle).foregroundStyle(.purple)
                        Text("Chưa có lời bài hát").font(.headline)
                        Text("Chọn tệp LRC đồng bộ hoặc TXT lời thường cho bài đang phát.")
                            .multilineTextAlignment(.center).foregroundStyle(.secondary)
                        if library.current?.serverLyricsURL != nil {
                            Button("Lấy lời từ máy chủ") { Task { await searchServerLyrics() } }.disabled(isSearching)
                        }
                        Button("Tìm lời trực tuyến") { Task { await searchOnline() } }
                            .buttonStyle(.borderedProminent).disabled(isSearching || library.current == nil)
                        if isSearching { ProgressView("Đang tìm lời…") }
                        Button(isImportingLyrics ? "Đang đọc lời…" : "Nhập lời LRC/TXT") { beginImport() }.disabled(library.current == nil || isImportingLyrics)
                        if let track = library.current, track.stableID == nil {
                            Button("Tìm lời nhúng trong tệp") { Task { await searchEmbeddedLyrics() } }.disabled(isSearching)
                        }
                        Button("Tự viết hoặc dán lời") { beginEditing() }.disabled(library.current == nil)
                    }.padding()
                } else {
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: 22) {
                                if !needle.isEmpty {
                                    Text("Đang lọc \(displayed.count)/\(lyrics.count) dòng; tự cuộn tạm dừng khi tìm kiếm. Nút mốc trước/sau vẫn xét toàn bộ lời.")
                                        .font(.footnote).foregroundStyle(.secondary)
                                }
                                if displayed.isEmpty { Text("Không tìm thấy dòng lời phù hợp.").foregroundStyle(.secondary) }
                                ForEach(displayed) { line in
                                    Button { if isTimed { library.seek(to: max(0, line.time - timingOffset)) } } label: {
                                        renderedLine(line)
                                            .font(.title2.bold())
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                    }
                                    .buttonStyle(.plain)
                                    .id(line.id)
                                }
                            }.padding(24)
                        }
                        .onChange(of: currentIndex) { index in
                            guard autoFollow, needle.isEmpty, let index = index else { return }
                            withAnimation(.easeInOut(duration: 0.3)) { proxy.scrollTo(index, anchor: .center) }
                        }
                    }
                }
            }
            .searchable(text: $lyricQuery, prompt: "Tìm trong lời hiện tại")
            .safeAreaInset(edge: .bottom) {
                if !lyrics.isEmpty && isTimed {
                    VStack(spacing: 8) {
                        HStack(spacing: 20) {
                            Button { seekAdjacent(forward: false) } label: { Label("Mốc trước", systemImage: "backward.end") }
                                .disabled(LRCParser.adjacentTime(lyrics, position: library.position + timingOffset, forward: false) == nil)
                            Button { seekAdjacent(forward: true) } label: { Label("Mốc sau", systemImage: "forward.end") }
                                .disabled(LRCParser.adjacentTime(lyrics, position: library.position + timingOffset, forward: true) == nil)
                        }.font(.caption)
                        HStack(spacing: 16) {
                            Button { changeOffset(-0.25) } label: { Image(systemName: "minus.circle") }
                                .accessibilityLabel("Lời chậm hơn 0,25 giây")
                            VStack(spacing: 2) {
                                Text("Độ trễ lời").font(.caption).foregroundStyle(.secondary)
                                Text(String(format: "%+.2f giây", timingOffset)).font(.caption.monospacedDigit())
                            }
                            Button { changeOffset(0.25) } label: { Image(systemName: "plus.circle") }
                                .accessibilityLabel("Lời sớm hơn 0,25 giây")
                            Button("Đặt lại") { setOffset(0) }.font(.caption)
                        }
                    }
                    .padding(.horizontal).padding(.vertical, 10)
                    .frame(maxWidth: .infinity).background(.ultraThinMaterial)
                }
            }
            .navigationTitle("Lời bài hát").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) { Button("Đóng") { dismiss() } }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Menu {
                        Toggle("Tự cuộn theo lời", isOn: $autoFollow)
                        Toggle("Tô sáng từng đoạn nếu có", isOn: $wordHighlight)
                        Divider()
                        Button("Tìm lời trực tuyến") { Task { await searchOnline() } }.disabled(isSearching)
                        if library.current?.serverLyricsURL != nil {
                            Button("Lấy lời từ máy chủ") { Task { await searchServerLyrics() } }.disabled(isSearching)
                        }
                        if let track = library.current, track.stableID == nil {
                            Button("Tìm lời nhúng trong tệp") { Task { await searchEmbeddedLyrics() } }.disabled(isSearching)
                        }
                        Button("Nhập lời LRC/TXT") { beginImport() }.disabled(library.current == nil || isImportingLyrics)
                        Button("Sửa lời thủ công") { beginEditing() }.disabled(library.current == nil)
                        if !lyrics.isEmpty {
                            Button("Xuất tệp lời") { prepareExport() }
                            Button("Chia sẻ một đoạn lời") {
                                shareDraft = LyricsShareDraft(lines: lyrics,
                                    title: library.current.map { library.displayTitle($0) },
                                    artist: library.current.map { library.displayArtist($0) })
                            }
                            Button("Xóa lời đã lưu", role: .destructive) { deleteTrackID = savedTrackID }
                        }
                    } label: { Image(systemName: "ellipsis.circle") }
                }
            }
            .fileExporter(isPresented: $exporting, document: exportDocument, contentType: exportType, defaultFilename: exportFilename) { result in
                if case .failure = result { message = "Không thể xuất tệp lời." }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.data], allowsMultipleSelection: false) { result in
                do {
                    guard let url = try result.get().first, let trackID = importTrackID else { return }
                    guard library.current?.id == trackID else {
                        message = "Bài hát đã thay đổi. Hãy nhập lại lời cho bài hiện tại."; return
                    }
                    isImportingLyrics = true
                    Task {
                        defer { isImportingLyrics = false }
                        do {
                            let imported = try await Task.detached(priority: .userInitiated) { try LyricsImport.read(url) }.value
                            guard library.current?.id == trackID else {
                                message = "Bài hát đã thay đổi trong khi đọc lời. Hãy nhập lại."; return
                            }
                            stageReplacement(trackID: trackID, result: imported, original: importOriginal, source: "Tệp LRC/TXT")
                        } catch BoundedFileReader.Failure.tooLarge {
                            message = "Tệp lời lớn hơn giới hạn 1 MB."
                        } catch LyricsImport.Failure.unsupported {
                            message = "Hãy chọn tệp .lrc hoặc .txt."
                        } catch LyricsImport.Failure.invalidText {
                            message = "Tệp không phải văn bản UTF-8."
                        } catch LyricsImport.Failure.noLyrics {
                            message = "Không có lời hợp lệ, hoặc tệp vượt giới hạn số dòng/độ dài dòng. Tệp LRC cần có mốc thời gian."
                        } catch { message = "Không thể đọc tệp lời từ nhà cung cấp." }
                    }
                } catch { message = "Không thể chọn tệp lời." }
            }
            .confirmationDialog("Chọn bản lời bài hát", isPresented: $showCandidates, titleVisibility: .visible) {
                ForEach(candidates, id: \.id) { candidate in
                    Button(candidate.description) { selectCandidate(candidate) }
                }
                Button("Hủy", role: .cancel) { candidates = [] }
            } message: { Text("So sánh tên bài, nghệ sĩ và album để chọn đúng bản thu.") }
            .confirmationDialog("Chọn lời nhúng", isPresented: $showEmbeddedCandidates, titleVisibility: .visible) {
                ForEach(embeddedCandidates) { candidate in
                    Button(candidate.label) {
                        if let id = embeddedTrackID, library.current?.id == id {
                            stageReplacement(trackID: id, result: candidate.result, original: embeddedOriginal, source: "Lời nhúng · \(candidate.label)")
                        } else { message = "Bài đang phát đã thay đổi; hãy đọc lại." }
                        embeddedCandidates = []; embeddedTrackID = nil
                    }
                }
                Button("Hủy", role: .cancel) { embeddedCandidates = []; embeddedTrackID = nil }
            } message: { Text("Đọc một số tag ID3, FLAC/Ogg, M4A/MP4 hoặc WAV/AIFF, tối đa 8 bản. Hãy xem trước; không sửa tệp nhạc.") }
            .confirmationDialog("Chọn lời từ máy chủ", isPresented: $showServerCandidates, titleVisibility: .visible) {
                ForEach(Array(serverCandidates.indices), id: \.self) { index in
                    Button(serverCandidates[index].label) { selectServerLyrics(index) }
                }
                Button("Hủy", role: .cancel) { serverCandidates = []; serverCandidateTrackID = nil }
            } message: { Text("Lời đã chọn sẽ thay thế lời hiện lưu cho bài này. Các bản chính, dịch và phiên âm là các lựa chọn độc lập, không hiển thị đồng thời. Mốc từng đoạn chỉ dùng khi dữ liệu khớp đầy đủ.") }
            .confirmationDialog("Xóa lời đã lưu?", isPresented: Binding(get: { deleteTrackID != nil }, set: { if !$0 { deleteTrackID = nil } }), titleVisibility: .visible) {
                if let id = deleteTrackID {
                    Button("Xóa lời", role: .destructive) {
                        guard library.current?.id == id else { deleteTrackID = nil; return }
                        UserDefaults.standard.removeObject(forKey: storageKey(id))
                        lyrics = []
                        isTimed = true
                        deleteTrackID = nil
                    }
                }
                Button("Hủy", role: .cancel) { deleteTrackID = nil }
            } message: { Text("Chỉ xóa lời lưu trong Onye cho bài hiện tại; không xóa tệp nhạc hoặc tệp LRC gốc.") }
            .sheet(item: $replacement) { draft in
                LyricsReplacementView(draft: draft) { trackID, result in
                    guard library.current?.id == trackID else { return }
                    lyrics = result.lines
                    isTimed = result.isTimed
                }.environmentObject(library)
            }
            .sheet(item: $editDraft) { draft in
                LyricsEditorView(draft: draft) { trackID, result in
                    guard library.current?.id == trackID else { return }
                    lyrics = result.lines
                    isTimed = result.isTimed
                }.environmentObject(library)
            }
            .sheet(item: $shareDraft) { draft in
                LyricsShareView(lines: draft.lines, title: draft.title, artist: draft.artist)
            }
            .onAppear { loadLyrics() }
            .onChange(of: library.current?.id) { _ in loadLyrics() }
            .alert("Lời bài hát", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("Đóng", role: .cancel) { message = nil }
            } message: { Text(message ?? "") }
        }
    }

    private struct LyricsResponse: Decodable {
        let id: Int
        let trackName: String
        let artistName: String
        let albumName: String?
        let duration: Double?
        let syncedLyrics: String?
        let plainLyrics: String?

        var description: String {
            let album = albumName.flatMap { $0.isEmpty ? nil : $0 }.map { " · " + $0 } ?? ""
            let seconds = duration.flatMap { $0.isFinite && $0 >= 0 && $0 < 86400 ? Int($0) : nil }
            let time = seconds.map { String(format: " · %d:%02d", $0 / 60, $0 % 60) } ?? ""
            let kind = syncedLyrics.flatMap { $0.utf8.count <= 1_000_000 && !LRCParser.parse($0).isEmpty ? $0 : nil } == nil ? " · lời thường" : " · đồng bộ"
            return trackName + " — " + artistName + album + time + kind
        }
    }

    private func stageReplacement(trackID: String, result: ImportedLyrics, original: String?, source: String) {
        guard let track = library.current, track.id == trackID else { message = "Bài đang phát đã thay đổi."; return }
        replacement = LyricsReplacementDraft(trackID: trackID, title: library.displayTitle(track), source: source,
                                             original: original, result: result)
    }

    private func selectCandidate(_ candidate: LyricsResponse) {
        guard let trackID = candidateTrackID, library.current?.id == trackID else {
            message = "Bài hát đã thay đổi. Hãy tìm lại lời cho bài hiện tại."; return
        }
        var prepared: ImportedLyrics?
        if let raw = candidate.syncedLyrics { prepared = try? LyricsImport.prepare(Data(raw.utf8), fileExtension: "lrc") }
        if prepared == nil, let raw = candidate.plainLyrics { prepared = try? LyricsImport.prepare(Data(raw.utf8), fileExtension: "txt") }
        guard let result = prepared else { message = "Bản lời không còn hợp lệ."; return }
        candidates = []
        stageReplacement(trackID: trackID, result: result, original: onlineOriginal, source: "LRCLIB")
    }

    @MainActor
    private func searchEmbeddedLyrics() async {
        guard !isSearching, let track = library.current, track.stableID == nil,
              library.tracks.contains(where: { $0.id == track.id }) else { return }
        let original = UserDefaults.standard.string(forKey: storageKey(track.id))
        isSearching = true
        defer { isSearching = false }
        do {
            let results = try await Task.detached(priority: .userInitiated) { try EmbeddedLyricsReader.read(track.url) }.value
            guard library.current?.id == track.id, library.current?.stableID == nil,
                  library.tracks.contains(where: { $0.id == track.id }) else { message = "Bài đã đổi hoặc bị xóa; hãy thử lại."; return }
            guard !results.isEmpty else { message = "Không thấy lời nhúng hợp lệ trong các tag được hỗ trợ."; return }
            embeddedOriginal = original
            embeddedTrackID = track.id
            embeddedCandidates = results
            showEmbeddedCandidates = true
        } catch EmbeddedID3Lyrics.Failure.tooLarge { message = "Tag ID3 lớn hơn 2 MB; không đọc." }
        catch EmbeddedFLACLyrics.Failure.tooLarge { message = "Metadata lời vượt giới hạn; không đọc tiếp." }
        catch EmbeddedOggLyrics.Failure.tooLarge { message = "Metadata Ogg vượt giới hạn; không đọc tiếp." }
        catch EmbeddedMP4Lyrics.Failure.tooLarge { message = "Metadata MP4 vượt giới hạn; không đọc tiếp." }
        catch EmbeddedChunkedLyrics.Failure.tooLarge { message = "Metadata WAV/AIFF vượt giới hạn; không đọc tiếp." }
        catch EmbeddedID3Lyrics.Failure.changed { message = "Tệp đã thay đổi trong lúc đọc; hãy thử lại." }
        catch EmbeddedFLACLyrics.Failure.changed { message = "Tệp đã thay đổi trong lúc đọc; hãy thử lại." }
        catch EmbeddedOggLyrics.Failure.changed { message = "Tệp đã thay đổi trong lúc đọc; hãy thử lại." }
        catch EmbeddedMP4Lyrics.Failure.changed { message = "Tệp đã thay đổi trong lúc đọc; hãy thử lại." }
        catch EmbeddedChunkedLyrics.Failure.changed { message = "Tệp đã thay đổi trong lúc đọc; hãy thử lại." }
        catch { message = "Không thể đọc lời nhúng. Chỉ hỗ trợ một số tag ID3, FLAC, Ogg, M4A/MP4 và WAV/AIFF; định dạng khác chưa được hỗ trợ." }
    }

    @MainActor
    private func searchServerLyrics() async {
        guard !isSearching, let track = library.current, let url = track.serverLyricsURL else { return }
        serverOriginal = UserDefaults.standard.string(forKey: storageKey(track.id))
        isSearching = true
        defer { isSearching = false }
        do {
            let response: SubsonicLyricsEnvelope.Response
            // V2 là tùy chọn; thử V1 nếu máy chủ từ chối hoặc phản hồi V2 không đọc được.
            do {
                guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { throw URLError(.badURL) }
                var items = components.queryItems ?? []
                items.removeAll { $0.name.lowercased() == "enhanced" }
                items.append(URLQueryItem(name: "enhanced", value: "true"))
                components.queryItems = items
                guard let enhancedURL = components.url else { throw URLError(.badURL) }
                let data = try await BoundedHTTPData.get(enhancedURL, maximum: 2_000_000)
                let value = try JSONDecoder().decode(SubsonicLyricsEnvelope.self, from: data).response
                guard value.status == "ok" else { throw URLError(.badServerResponse) }
                response = value
            } catch {
                try Task.checkCancellation()
                guard library.current?.id == track.id else { message = "Bài hát đã đổi. Hãy tải lại lời."; return }
                let data = try await BoundedHTTPData.get(url, maximum: 2_000_000)
                response = try JSONDecoder().decode(SubsonicLyricsEnvelope.self, from: data).response
            }
            guard library.current?.id == track.id else { message = "Bài hát đã đổi. Hãy tải lại lời."; return }
            guard response.status == "ok" else { message = "Máy chủ không hỗ trợ lời bài hát hoặc từ chối yêu cầu."; return }
            let matches = Array((response.lyricsList?.structuredLyrics ?? []).prefix(30).filter { $0.prepare() != nil }.prefix(10))
            guard !matches.isEmpty else { message = "Máy chủ không trả lời hợp lệ cho bài này."; return }
            serverCandidates = matches
            serverCandidateTrackID = track.id
            showServerCandidates = true
        } catch { message = "Không thể lấy lời từ máy chủ; kiểm tra kết nối hoặc hỗ trợ OpenSubsonic." }
    }

    private func selectServerLyrics(_ index: Int) {
        guard let id = serverCandidateTrackID, library.current?.id == id,
              serverCandidates.indices.contains(index), let result = serverCandidates[index].prepare() else {
            message = "Bài hát đã đổi hoặc lời không hợp lệ. Hãy thử lại."; return
        }
        stageReplacement(trackID: id, result: result, original: serverOriginal, source: "Máy chủ Subsonic")
        serverCandidates = []
        serverCandidateTrackID = nil
    }

    @MainActor
    private func searchOnline() async {
        guard !isSearching, let track = library.current else { return }
        let title = library.displayTitle(track)
        let artist = library.effectiveArtist(track) ?? ""
        guard !artist.isEmpty else {
            message = "Tệp này chưa có tên nghệ sĩ trong metadata. Hãy nhập LRC thủ công hoặc thêm metadata trước."
            return
        }
        onlineOriginal = UserDefaults.standard.string(forKey: storageKey(track.id))
        var components = URLComponents(string: "https://lrclib.net/api/search")!
        components.queryItems = [URLQueryItem(name: "track_name", value: title),
                                 URLQueryItem(name: "artist_name", value: artist)]
        guard let url = components.url else { message = "Không thể tạo yêu cầu tìm lời."; return }
        isSearching = true
        defer { isSearching = false }
        do {
            // Không theo redirect; giới hạn ngay khi tải thay vì sau khi cấp phát toàn bộ phản hồi.
            let data = try await BoundedHTTPData.get(url, maximum: 2_000_000)
            let results = try JSONDecoder().decode([LyricsResponse].self, from: data)
            let matches = Array(results.filter { candidate in
                if let text = candidate.syncedLyrics, text.utf8.count <= 1_000_000, !LRCParser.parse(text).isEmpty { return true }
                if let plain = candidate.plainLyrics, (LyricsImport.plainMarker + plain).utf8.count <= LRCParser.maximumBytes,
                   !LyricsImport.plainLines(plain).isEmpty, !plain.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return true }
                return false
            }.prefix(10))
            guard library.current?.id == track.id else {
                message = "Bài hát đã thay đổi trong khi tìm lời. Hãy tìm lại."; return
            }
            guard !matches.isEmpty else {
                message = "Không tìm thấy lời cho bài này trên LRCLIB."; return
            }
            candidates = matches
            candidateTrackID = track.id
            showCandidates = true
        } catch BoundedDownload.Failure.tooLarge {
            message = "Dữ liệu lời quá lớn."
        } catch {
            // Không hiển thị URL tìm kiếm có chứa tên bài và nghệ sĩ.
            message = "Không tìm được lời. Hãy kiểm tra kết nối và thử lại."
        }
    }

    private func prepareExport() {
        guard let track = library.current, savedTrackID == track.id,
              let payload = LyricsExport.prepare(raw: UserDefaults.standard.string(forKey: storageKey(track.id)),
                                                 title: library.displayTitle(track)) else {
            message = "Không có lời hợp lệ để xuất."; return
        }
        exportDocument = LyricsExportDocument(data: payload.data)
        exportFilename = payload.filename
        exportType = payload.contentType
        exporting = true
    }

    private func beginEditing() {
        guard let track = library.current else { return }
        editDraft = LyricsEditorDraft(trackID: track.id,
            original: UserDefaults.standard.string(forKey: storageKey(track.id)), title: library.displayTitle(track))
    }

    private func beginImport() {
        guard let trackID = library.current?.id else { return }
        importTrackID = trackID
        importOriginal = UserDefaults.standard.string(forKey: storageKey(trackID))
        importing = true
    }

    private func offsetKey(_ trackID: String) -> String {
        "onye.lrc.offset." + Data(trackID.utf8).base64EncodedString()
    }

    private func seekAdjacent(forward: Bool) {
        guard isTimed, let target = LRCParser.adjacentTime(lyrics, position: library.position + timingOffset, forward: forward) else { return }
        library.seek(to: max(0, target - timingOffset))
    }

    private func changeOffset(_ delta: Double) {
        setOffset(timingOffset + delta)
    }

    private func setOffset(_ value: Double) {
        guard let trackID = savedTrackID else { return }
        timingOffset = min(30, max(-30, value))
        UserDefaults.standard.set(timingOffset, forKey: offsetKey(trackID))
    }

    private func storageKey(_ trackID: String) -> String {
        "onye.lrc." + Data(trackID.utf8).base64EncodedString()
    }

    private func loadLyrics() {
        showCandidates = false
        showEmbeddedCandidates = false
        embeddedCandidates = []
        embeddedTrackID = nil
        candidates = []
        candidateTrackID = nil
        savedTrackID = library.current?.id
        timingOffset = savedTrackID.map { UserDefaults.standard.double(forKey: offsetKey($0)) } ?? 0
        guard let id = savedTrackID, let raw = UserDefaults.standard.string(forKey: storageKey(id)) else { lyrics = []; isTimed = true; return }
        let marker = LyricsImport.plainMarker
        if raw.hasPrefix(marker) {
            isTimed = false
            lyrics = LyricsImport.plainLines(String(raw.dropFirst(marker.count)))
        } else {
            isTimed = true
            lyrics = LRCParser.parse(raw)
        }
    }
}
