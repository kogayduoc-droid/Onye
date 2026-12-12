import SwiftUI
import CryptoKit

/// Kết nối theo Subsonic API. Thông tin đăng nhập chỉ tồn tại trong bộ nhớ của màn hình này.
struct SubsonicSong: Decodable, Identifiable {
    let id: String
    let title: String
    let artist: String?
    let artistId: String?
    let album: String?
    let coverArt: String?
    let starred: String?
    let suffix: String?
    let genre: String?
    var userRating: Int?
    let technical: SubsonicSongTechnical
    let serverReplayGain: SubsonicReplayGain?

    enum CodingKeys: String, CodingKey { case id, title, artist, artistId, album, coverArt, starred, suffix, genre, userRating, replayGain }
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        artist = try container.decodeIfPresent(String.self, forKey: .artist)
        artistId = try? container.decode(String.self, forKey: .artistId)
        album = try container.decodeIfPresent(String.self, forKey: .album)
        coverArt = try container.decodeIfPresent(String.self, forKey: .coverArt)
        starred = try container.decodeIfPresent(String.self, forKey: .starred)
        suffix = try? container.decode(String.self, forKey: .suffix)
        genre = try? container.decode(String.self, forKey: .genre)
        technical = try SubsonicSongTechnical(from: decoder)
        serverReplayGain = try? container.decode(SubsonicReplayGain.self, forKey: .replayGain)
        if let value = try? container.decode(Int.self, forKey: .userRating) {
            userRating = RatingRules.displayed(value)
        } else if let text = try? container.decode(String.self, forKey: .userRating), let value = Int(text) {
            userRating = RatingRules.displayed(value)
        } else { userRating = nil }
    }
}

struct SubsonicAlbum: Decodable, Identifiable {
    let id: String
    let name: String
    let artist: String?
    let songCount: Int?
    var starred: String?
}

struct SubsonicArtist: Decodable, Identifiable {
    let id: String
    let name: String
    let albumCount: Int?
    var starred: String?
}

struct SubsonicPlaylist: Decodable, Identifiable {
    let id: String
    let name: String
    let songCount: Int?
    let owner: String?
}

private struct SubsonicEnvelope: Decodable {
    let response: SubsonicResponse
    enum CodingKeys: String, CodingKey { case response = "subsonic-response" }
}
private struct SubsonicResponse: Decodable {
    let status: String
    let error: SubsonicError?
    let searchResult3: SubsonicSearchResult?
    let song: SubsonicSong?
    let albumList2: SubsonicAlbumList?
    let album: SubsonicAlbumContent?
    let playlists: SubsonicPlaylists?
    let playlist: SubsonicPlaylistContent?
    let artists: SubsonicArtistCollection?
    let artist: SubsonicArtistContent?
    let starred2: SubsonicStarred?
    let randomSongs: SubsonicRandomSongs?
    let similarSongs2: SubsonicRecommendedSongs?
    let topSongs: SubsonicRecommendedSongs?
    let genres: SubsonicGenres?
    let songsByGenre: SubsonicGenreSongs?
    let musicFolders: SubsonicMusicFolders?
    let indexes: SubsonicIndexes?
    let directory: SubsonicDirectory?
    let artistInfo2: SubsonicArtistInfo?
    let albumInfo: SubsonicAlbumInfo?
    let podcasts: SubsonicPodcastCollection?
    let nowPlaying: SubsonicNowPlayingCollection?
    let playQueue: SubsonicSavedQueue?
    let bookmarks: SubsonicBookmarks?
}
private struct SubsonicError: Decodable { let code: Int? }
struct SubsonicSearchResult: Decodable {
    let song: [SubsonicSong]?
    let artist: [SubsonicArtist]?
    let album: [SubsonicAlbum]?
}
private struct SubsonicAlbumList: Decodable { let album: [SubsonicAlbum]? }
private struct SubsonicAlbumContent: Decodable { let id: String?; let song: [SubsonicSong]? }
private struct SubsonicPlaylists: Decodable { let playlist: [SubsonicPlaylist]? }
private struct SubsonicPlaylistContent: Decodable { let id: String?; let entry: [SubsonicSong]? }
private struct SubsonicArtistCollection: Decodable { let index: [SubsonicArtistIndex]? }
private struct SubsonicArtistIndex: Decodable { let artist: [SubsonicArtist]? }
private struct SubsonicArtistContent: Decodable { let id: String?; let album: [SubsonicAlbum]? }
struct SubsonicStarred: Decodable {
    let song: [SubsonicSong]?
    let album: [SubsonicAlbum]?
    let artist: [SubsonicArtist]?
}
private struct SubsonicRandomSongs: Decodable { let song: [SubsonicSong]? }
struct SubsonicRecommendedSongs: Decodable { let song: [SubsonicSong]? }
private struct SubsonicGenres: Decodable { let genre: [SubsonicGenre]? }
private struct SubsonicGenreSongs: Decodable { let song: [SubsonicSong]? }

@MainActor
final class SubsonicSearchModel: ObservableObject {
    @Published private(set) var musicFolders: [SubsonicMusicFolder] = []
    @Published private(set) var selectedMusicFolderID: String?
    @Published private(set) var directoryLinks: [SubsonicDirectoryLink] = []
    @Published private(set) var directoryPath: [SubsonicDirectoryLink] = []
    @Published private(set) var directoryLoaded = false
    @Published var baseURL = ""
    @Published var username = ""
    @Published var password = ""
    @Published var query = ""
    @Published private(set) var recentSearchItems: [SubsonicRecentItem] = []
    @Published var maxBitrate: Int = UserDefaults.standard.integer(forKey: "onye.subsonic.maxBitrate")
    @Published var originalDownloads = UserDefaults.standard.bool(forKey: "onye.subsonic.originalDownloads")
    @Published var results: [SubsonicSong] = []
    @Published var albums: [SubsonicAlbum] = []
    @Published var artists: [SubsonicArtist] = []
    @Published var genres: [SubsonicGenre] = []
    @Published var hasMoreGenreSongs = false
    private var activeGenre: String?
    private var genreOffset = 0
    @Published var albumSectionTitle = "Album"
    @Published var hasMoreAlbums = false
    @Published var albumOrder = SubsonicAlbumOrder.newest
    @Published var albumYearFrom = "2000"
    @Published var albumYearTo = String(Calendar.current.component(.year, from: Date()))
    private var activeAlbumFilter: SubsonicAlbumFilter?
    private var albumOffset = 0
    @Published var playlists: [SubsonicPlaylist] = []
    @Published private(set) var podcastChannels: [SubsonicPodcastChannel] = []
    @Published private(set) var podcastEpisodes: [SubsonicPodcastEpisode] = []
    @Published private(set) var activePodcast: SubsonicPodcastChannel?
    @Published private(set) var serverResumeCandidate: ServerQueueResumeCandidate?
    @Published private(set) var serverBookmarks: [SubsonicBookmark] = []
    @Published private(set) var serverBookmarksLoaded = false
    @Published private(set) var serverBookmarksSummary = ""
    private var serverBookmarksRequestID: UUID?
    @Published private(set) var nowPlayingEntries: [SubsonicNowPlayingEntry] = []
    @Published private(set) var nowPlayingLoaded = false
    @Published private(set) var nowPlayingTruncated = false
    private var nowPlayingRequestID: UUID?
    @Published var activePlaylist: SubsonicPlaylist?
    private var activePlaylistEntries: [SubsonicSong] = []
    @Published var resultTitle = "Kết quả tìm kiếm"
    @Published var hasMoreSongs = false
    private var searchOffset = 0
    private var activeSearchTerm: String?
    @Published var hasMoreSearchArtists = false
    @Published var hasMoreSearchAlbums = false
    private var searchArtistOffset = 0
    private var searchAlbumOffset = 0
    var showingSearchArtists: Bool { activeSearchTerm != nil }
    @Published var isLoading = false
    @Published var error: String?
    @Published var notice: String?
    @Published var hasSavedCredentials = false
    @Published var collectionInfo: SubsonicCollectionInfo?
    @Published private(set) var diagnostics: SubsonicDiagnosticResult?
    @Published private(set) var profiles: [ServerProfile] = []
    @Published private(set) var profilesAvailable = true
    @Published var playlistChoiceSong: SubsonicSong?
    @Published var showPlaylistChoices = false
    @Published var showBatchPlaylistChoices = false
    private var pendingPlaylistBatch: SubsonicPlaylistBatchPlan?
    @Published var bulkDownloadActive = false
    @Published var bulkCompleted = 0
    @Published var bulkTotal = 0
    private var bulkCancelRequested = false
    private var lastSuccessfulServer: URL?
    private var lastSuccessfulUser: String?
    private var lastSuccessfulPassword: String?

    func clearRecentSearchItems() { recentSearchItems = [] }

    func removeRecentSearchItem(_ item: SubsonicRecentItem) {
        recentSearchItems.removeAll { $0.id == item.id }
    }

    func clearRecentSearchItems(expected: [SubsonicRecentItem]) -> Bool {
        guard let cleared = SubsonicRecentSearch.clearing(expected: expected, current: recentSearchItems) else { return false }
        recentSearchItems = cleared
        return true
    }

    private func recordRecent(kind: SubsonicRecentKey.Kind, id: String, title: String, byline: String?) {
        guard let item = SubsonicRecentSearch.item(kind: kind, id: id, title: title, byline: byline),
              let updated = SubsonicRecentSearch.record(item, existing: recentSearchItems) else { return }
        recentSearchItems = updated
    }

    func rememberSearchSong(_ song: SubsonicSong) {
        guard let term = activeSearchTerm, SearchPagePolicy.queryMatches(query, previous: term),
              results.contains(where: { $0.id == song.id }), (try? requireSameConnection()) != nil else { return }
        recordRecent(kind: .song, id: song.id, title: song.title, byline: song.artist)
    }

    func clearDiagnostics() { diagnostics = nil }

    func checkConnection() async {
        guard !isLoading, !bulkDownloadActive else { return }
        isLoading = true
        diagnostics = nil
        defer { isLoading = false }
        do {
            let server = try validatedServer()
            let user = username.trimmingCharacters(in: .whitespacesAndNewlines)
            let secret = password
            guard !user.isEmpty, !secret.isEmpty else { throw ServerError.message("Nhập tài khoản và mật khẩu.") }
            let ping = try requestURL(server: server, user: user, password: secret, endpoint: "ping", parameters: [])
            let data = try await BoundedHTTPData.get(ping, maximum: 250_000)
            let response = try JSONDecoder().decode(SubsonicDiagnosticEnvelope.self, from: data).response
            guard response.status == "ok" else { throw ServerError.message(SubsonicDiagnostics.safeError(response.error?.code)) }
            var extensions: [String: [Int]]?
            do {
                let url = try requestURL(server: server, user: user, password: secret, endpoint: "getOpenSubsonicExtensions", parameters: [])
                let data = try await BoundedHTTPData.get(url, maximum: 250_000)
                let extensionResponse = try JSONDecoder().decode(SubsonicDiagnosticEnvelope.self, from: data).response
                if extensionResponse.status == "ok" { extensions = SubsonicDiagnostics.extensions(extensionResponse.openSubsonicExtensions) }
            } catch { try Task.checkCancellation() }
            guard (try? validatedServer()) == server,
                  username.trimmingCharacters(in: .whitespacesAndNewlines) == user, password == secret else {
                throw ServerError.message("Thông tin kết nối đã đổi; hãy kiểm tra lại.")
            }
            diagnostics = SubsonicDiagnosticResult(apiVersion: SubsonicDiagnostics.apiVersion(response.version),
                                                   openSubsonic: response.openSubsonic, extensions: extensions)
        } catch { self.error = (error as? ServerError)?.description ?? "Không thể kiểm tra kết nối; kiểm tra HTTPS, mạng và máy chủ." }
    }

    func loadProfiles() {
        do { profiles = try ServerProfileStore.loadProfiles(); profilesAvailable = true }
        catch { profilesAvailable = false; self.error = "Không thể đọc danh sách cấu hình máy chủ; chưa thay đổi dữ liệu." }
    }

    func createProfile(name: String) {
        do {
            let server = try validatedServer().absoluteString
            _ = try ServerProfileStore.create(name: name, server: server, username: username, password: password)
            loadProfiles()
            notice = "Đã lưu cấu hình và mật khẩu trong Keychain. Chưa kiểm tra kết nối."
        } catch { self.error = "Không thể lưu cấu hình: kiểm tra tên, địa chỉ HTTPS, tài khoản, mật khẩu, giới hạn 20 cấu hình và quyền Keychain." }
    }

    func selectProfile(_ profile: ServerProfile) {
        guard !isLoading, !bulkDownloadActive else { return }
        do {
            let secret = try ServerProfileStore.password(for: profile)
            resetServerContent()
            lastSuccessfulServer = nil
            lastSuccessfulUser = nil
            lastSuccessfulPassword = nil
            baseURL = profile.server
            username = profile.username
            password = secret
            notice = "Đã nạp cấu hình. Hãy tải lại dữ liệu; bài đang phát hoặc hàng đợi cũ không tự thay đổi."
        } catch { self.error = "Không thể đọc mật khẩu của cấu hình từ Keychain; dữ liệu đang hiển thị chưa thay đổi." }
    }

    func deleteProfile(_ profile: ServerProfile) {
        do {
            try ServerProfileStore.delete(profile)
            loadProfiles()
            notice = "Đã xóa cấu hình và mục mật khẩu trong Keychain; kết nối đang dùng không tự ngắt."
        } catch { self.error = "Không thể xóa cấu hình hoặc mật khẩu Keychain; hãy thử lại." }
    }

    func loadSavedCredentials() {
        do {
            if let saved = try ServerCredentials.load() {
                baseURL = saved.0
                username = saved.1
                password = saved.2
                hasSavedCredentials = true
            }
        } catch { self.error = "Không thể đọc thông tin đăng nhập từ Keychain." }
    }

    func saveCredentials() {
        do {
            let server = try validatedServer().absoluteString
            let user = username.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !user.isEmpty, !password.isEmpty else { throw ServerError.message("Nhập tài khoản và mật khẩu trước khi lưu.") }
            try ServerCredentials.save(server: server, username: user, password: password)
            hasSavedCredentials = true
            notice = "Đã lưu mật khẩu trong Keychain trên thiết bị này."
        } catch {
            self.error = (error as? ServerError)?.description ?? "Không thể lưu thông tin đăng nhập vào Keychain."
        }
    }

    func forgetCredentials() {
        do {
            try ServerCredentials.removeSaved()
            password = ""
            hasSavedCredentials = false
            lastSuccessfulServer = nil
            lastSuccessfulUser = nil
            lastSuccessfulPassword = nil
            resetServerContent()
            notice = "Đã xóa thông tin đăng nhập đã lưu."
        } catch { self.error = "Không thể xóa thông tin đăng nhập khỏi Keychain." }
    }

    private func validatedServer() throws -> URL {
        guard let server = SubsonicRequestBuilder.server(from: baseURL) else {
            throw ServerError.message("Nhập địa chỉ máy chủ HTTPS hợp lệ, không chứa tài khoản hoặc tham số.")
        }
        return server
    }

    private func requestURL(server: URL, user: String, password: String, endpoint: String,
                            parameters: [URLQueryItem]) throws -> URL {
        // Token MD5 là yêu cầu tương thích của Subsonic, không phải mã hóa mật khẩu.
        let salt = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
        guard let url = SubsonicRequestBuilder.make(server: server, user: user, password: password,
                                                     endpoint: endpoint, parameters: parameters, salt: salt) else {
            throw ServerError.message("Không tạo được yêu cầu máy chủ.")
        }
        return url
    }

    private func resetSearchPagination() {
        hasMoreSongs = false
        searchOffset = 0
        activeSearchTerm = nil
        hasMoreSearchArtists = false
        hasMoreSearchAlbums = false
        searchArtistOffset = 0
        searchAlbumOffset = 0
        hasMoreGenreSongs = false
        activeGenre = nil
        genreOffset = 0
    }

    /// Bỏ phạm vi và dữ liệu cũ trước khi gửi yêu cầu sang kết nối khác.
    private func discardPreviousConnectionIfChanged(server: URL, user: String, secret: String) {
        guard lastSuccessfulServer != nil,
              lastSuccessfulServer != server || lastSuccessfulUser != user || lastSuccessfulPassword != secret else { return }
        resetServerContent()
        lastSuccessfulServer = nil
        lastSuccessfulUser = nil
        lastSuccessfulPassword = nil
        notice = "Thông tin kết nối đã đổi; đã bỏ danh sách và phạm vi thư mục cũ."
    }

    /// Không dùng lại danh sách của tài khoản cũ với URL/token của tài khoản mới.
    private func rememberConnection(server: URL, user: String, secret: String) {
        if lastSuccessfulServer != nil && (lastSuccessfulServer != server || lastSuccessfulUser != user || lastSuccessfulPassword != secret) {
            resetServerContent()
        }
        lastSuccessfulServer = server
        lastSuccessfulUser = user
        lastSuccessfulPassword = secret
    }

    private func resetServerContent(clearFolders: Bool = true) {
        recentSearchItems = []
        collectionInfo = nil
        serverResumeCandidate = nil
        clearServerBookmarks()
        clearNowPlaying()
        podcastChannels = []
        podcastEpisodes = []
        activePodcast = nil
        if clearFolders { musicFolders = []; selectedMusicFolderID = nil }
        directoryLinks = []
        directoryPath = []
        directoryLoaded = false
        results = []
        artists = []
        genres = []
        albums = []
        playlists = []
        activePlaylist = nil
        activePlaylistEntries = []
        playlistChoiceSong = nil
        showPlaylistChoices = false
        showBatchPlaylistChoices = false
        pendingPlaylistBatch = nil
        hasMoreAlbums = false
        activeAlbumFilter = nil
        albumOffset = 0
        albumSectionTitle = "Album"
        resultTitle = "Kết quả tìm kiếm"
        resetSearchPagination()
    }

    func selectMusicFolder(_ id: String?) {
        guard !isLoading, id == nil || musicFolders.contains(where: { $0.id == id }) else { return }
        guard selectedMusicFolderID != id else { return }
        selectedMusicFolderID = id
        resetServerContent(clearFolders: false)
        notice = "Đã đổi phạm vi thư mục. Hãy tải lại danh sách; hàng đợi đang phát không thay đổi."
    }

    func loadMusicFolders() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let response = try await requestResponse(endpoint: "getMusicFolders", parameters: [])
            guard let collection = response.musicFolders else { throw ServerError.message("Máy chủ không trả danh sách thư mục nhạc.") }
            let valid = LibraryRules.unique((collection.musicFolder ?? []).filter(\.isValid), key: { $0.id })
            let folders = Array(valid.prefix(1_000))
            musicFolders = folders
            if valid.count > folders.count { notice = "Chỉ hiển thị 1.000 thư mục nhạc đầu tiên." }
            if let id = selectedMusicFolderID, !folders.contains(where: { $0.id == id }) {
                selectedMusicFolderID = nil
                resetServerContent(clearFolders: false)
                notice = "Thư mục trước không còn; phạm vi đã đổi về toàn bộ."
            }
        } catch { self.error = (error as? ServerError)?.description ?? "Không thể tải thư mục nhạc từ máy chủ." }
    }

    func loadDirectoryRoot() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let response = try await requestResponse(endpoint: "getIndexes", parameters: [])
            guard let indexes = response.indexes else { throw ServerError.message("Máy chủ không trả chỉ mục thư mục.") }
            let links = (indexes.shortcut?.items ?? []) + (indexes.index?.items ?? []).flatMap { $0.artist?.items ?? [] } + (indexes.child?.items ?? []).compactMap(\.directoryLink)
            directoryLinks = Array(LibraryRules.unique(links.filter(\.valid), key: { $0.id }).prefix(10_000))
            directoryPath = []
            directoryLoaded = true
            activePlaylist = nil; activePlaylistEntries = []
            resetSearchPagination()
            let songs = uniqueSongs((indexes.child?.items ?? []).compactMap(\.song))
            results = Array(songs.prefix(10_000))
            resultTitle = "Bài trong thư mục gốc"
            if links.count > 10_000 || songs.count > 10_000 { notice = "Chỉ hiển thị tối đa 10.000 thư mục và 10.000 bài đầu." }
        } catch { self.error = (error as? ServerError)?.description ?? "Không thể tải chỉ mục thư mục từ máy chủ." }
    }

    func openDirectory(_ link: SubsonicDirectoryLink) async {
        guard !isLoading, directoryLinks.contains(where: { $0.id == link.id }) else { return }
        guard directoryPath.count < 64, !directoryPath.contains(where: { $0.id == link.id }) else {
            error = "Không thể mở thư mục lặp hoặc vượt 64 cấp."; return
        }
        await loadDirectory(link, newPath: directoryPath + [link])
    }

    func directoryBack() async {
        guard !isLoading, !directoryPath.isEmpty else { return }
        let parent = Array(directoryPath.dropLast())
        if let last = parent.last { await loadDirectory(last, newPath: parent) }
        else { await loadDirectoryRoot() }
    }

    private func loadDirectory(_ link: SubsonicDirectoryLink, newPath: [SubsonicDirectoryLink]) async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            try requireSameConnection()
            let response = try await requestResponse(endpoint: "getMusicDirectory", parameters: [URLQueryItem(name: "id", value: link.id)])
            guard let directory = response.directory, directory.id == link.id else {
                throw ServerError.message("Thư mục trả về không hợp lệ. Hãy tải lại.")
            }
            let children = directory.child?.items ?? []
            directoryLinks = Array(LibraryRules.unique(children.compactMap(\.directoryLink), key: { $0.id }).prefix(10_000))
            directoryPath = newPath
            directoryLoaded = true
            activePlaylist = nil; activePlaylistEntries = []
            resetSearchPagination()
            let songs = uniqueSongs(children.compactMap(\.song))
            results = Array(songs.prefix(10_000))
            resultTitle = "Bài trong · " + link.name
            if children.count > 10_000 { notice = "Danh sách lớn; chỉ hiển thị tối đa 10.000 thư mục và 10.000 bài đầu." }
        } catch { self.error = (error as? ServerError)?.description ?? "Không thể mở thư mục trên máy chủ." }
    }

    private func uniqueSongs(_ songs: [SubsonicSong]) -> [SubsonicSong] {
        LibraryRules.unique(songs, key: { $0.id })
    }

    var searchDisplaySnapshot: SubsonicSearchDisplaySnapshot? {
        guard let term = activeSearchTerm else { return nil }
        return SubsonicSearchDisplaySnapshot(activeTerm: term, input: query, songIDs: results.map(\.id),
                                             artistIDs: artists.map(\.id), albumIDs: albums.map(\.id))
    }

    func clearDisplayedSearch(expected: SubsonicSearchDisplaySnapshot) -> Bool {
        guard !isLoading, searchDisplaySnapshot == expected else { return false }
        resetSearchPagination()
        results = []; artists = []; albums = []
        resultTitle = "Kết quả tìm kiếm"; albumSectionTitle = "Album"
        query = ""
        return true
    }

    func search() async {
        guard !isLoading else { return }
        do {
            let server = try validatedServer()
            let user = username.trimmingCharacters(in: .whitespacesAndNewlines)
            let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !user.isEmpty, !password.isEmpty, !term.isEmpty else {
                throw ServerError.message("Nhập tài khoản, mật khẩu và từ khóa tìm kiếm.")
            }
            let secret = password
            discardPreviousConnectionIfChanged(server: server, user: user, secret: secret)
            let folder = selectedMusicFolderID
            if folder != nil { try requireSameConnection() }
            let parameters = SubsonicFolderPolicy.parameters(SubsonicSearchParameters.make(query: term, page: .initial), endpoint: "search3", folder: folder)
            let url = try requestURL(server: server, user: user, password: secret, endpoint: "search3", parameters: parameters)
            isLoading = true
            defer { isLoading = false }
            let data = try await BoundedHTTPData.get(url, maximum: 2_000_000)
            let decoded = try JSONDecoder().decode(SubsonicEnvelope.self, from: data).response
            guard decoded.status == "ok" else { throw ServerError.message(SubsonicDiagnostics.safeError(decoded.error?.code)) }
            guard SearchPagePolicy.queryMatches(query, previous: term),
                  (try? validatedServer()) == server,
                  username.trimmingCharacters(in: .whitespacesAndNewlines) == user, password == secret, selectedMusicFolderID == folder else {
                throw ServerError.message("Từ khóa hoặc thông tin máy chủ đã đổi. Hãy tìm lại.")
            }
            guard let found = decoded.searchResult3 else { throw ServerError.message("Máy chủ không trả kết quả search3 hợp lệ; chưa áp dụng trang trả về.") }
            let page = found.song ?? []
            let artistPage = found.artist ?? []
            let albumPage = found.album ?? []
            guard let songs = SubsonicSearchPaging.append(existing: [], page: page, offset: 0, pageSize: SubsonicSearchParameters.songPageSize, id: { $0.id }),
                  let artistResults = SubsonicSearchPaging.append(existing: [], page: artistPage, offset: 0, pageSize: SubsonicSearchParameters.otherPageSize, id: { $0.id }),
                  let albumResults = SubsonicSearchPaging.append(existing: [], page: albumPage, offset: 0, pageSize: SubsonicSearchParameters.otherPageSize, id: { $0.id }) else {
                throw ServerError.message("Trang tìm kiếm không hợp lệ hoặc vượt kích thước yêu cầu; chưa áp dụng trang trả về.")
            }
            rememberConnection(server: server, user: user, secret: secret)
            resetSearchPagination()
            hasMoreAlbums = false
            albumOffset = 0
            albumSectionTitle = "Album"
            playlists = []
            activePlaylist = nil
            activePlaylistEntries = []
            results = songs.items
            artists = artistResults.items
            albums = albumResults.items
            activeSearchTerm = term
            searchOffset = songs.offset
            searchArtistOffset = artistResults.offset
            searchAlbumOffset = albumResults.offset
            hasMoreSongs = songs.hasMore
            hasMoreSearchArtists = artistResults.hasMore
            hasMoreSearchAlbums = albumResults.hasMore
            albumSectionTitle = "Album · kết quả tìm kiếm"
            resultTitle = "Bài hát · kết quả tìm kiếm"
        } catch {
            // Không hiện localizedDescription của URLSession: nó có thể chứa URL với token.
            self.error = (error as? ServerError)?.description ?? "Không thể kết nối hoặc đọc kết quả. Hãy kiểm tra máy chủ và kết nối mạng."
        }
    }

    func loadMoreSongs() async {
        guard !isLoading, hasMoreSongs, let term = activeSearchTerm else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            try requireSameConnection()
            guard SearchPagePolicy.queryMatches(query, previous: term) else {
                throw ServerError.message("Từ khóa đã đổi. Hãy tìm lại trước khi tải thêm.")
            }
            let response = try await requestResponse(endpoint: "search3", parameters:
                SubsonicSearchParameters.make(query: term, page: .songs(searchOffset)))
            guard SearchPagePolicy.queryMatches(query, previous: term) else {
                throw ServerError.message("Từ khóa đã đổi. Hãy tìm lại.")
            }
            guard let search = response.searchResult3 else { throw ServerError.message("Máy chủ không trả trang search3 hợp lệ; hãy tìm lại.") }
            let page = search.song ?? []
            guard let merged = SubsonicSearchPaging.append(existing: results, page: page, offset: searchOffset, pageSize: SubsonicSearchParameters.songPageSize, id: { $0.id }) else {
                hasMoreSongs = false
                throw ServerError.message("Trang bài hát không hợp lệ; giữ nguyên kết quả. Hãy tìm lại.")
            }
            results = merged.items
            searchOffset = merged.offset
            hasMoreSongs = merged.hasMore
            if merged.reachedLimit { notice = "Đã đạt giới hạn 10.000 mục bài hát server trả về; hãy thu hẹp từ khóa." }
        } catch {
            self.error = (error as? ServerError)?.description ?? "Không thể tải thêm kết quả. Kiểm tra kết nối."
        }
    }

    func loadMoreSearchArtists() async {
        guard !isLoading, hasMoreSearchArtists, let term = activeSearchTerm else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            try requireSameConnection()
            guard SearchPagePolicy.queryMatches(query, previous: term) else { throw ServerError.message("Từ khóa đã đổi. Hãy tìm lại.") }
            let response = try await requestResponse(endpoint: "search3", parameters:
                SubsonicSearchParameters.make(query: term, page: .artists(searchArtistOffset)))
            guard SearchPagePolicy.queryMatches(query, previous: term), activeSearchTerm == term else { throw ServerError.message("Từ khóa đã đổi. Hãy tìm lại.") }
            guard let search = response.searchResult3 else { throw ServerError.message("Máy chủ không trả trang search3 hợp lệ; hãy tìm lại.") }
            let page = search.artist ?? []
            guard let merged = SubsonicSearchPaging.append(existing: artists, page: page, offset: searchArtistOffset, pageSize: SubsonicSearchParameters.otherPageSize, id: { $0.id }) else {
                hasMoreSearchArtists = false
                throw ServerError.message("Trang nghệ sĩ không hợp lệ; giữ nguyên kết quả. Hãy tìm lại.")
            }
            artists = merged.items
            searchArtistOffset = merged.offset
            hasMoreSearchArtists = merged.hasMore
            if merged.reachedLimit { notice = "Đã đạt giới hạn 10.000 mục nghệ sĩ server trả về; hãy thu hẹp từ khóa." }
        } catch { self.error = (error as? ServerError)?.description ?? "Không thể tải thêm nghệ sĩ." }
    }

    func loadMoreSearchAlbums() async {
        guard !isLoading, hasMoreSearchAlbums, let term = activeSearchTerm else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            try requireSameConnection()
            guard SearchPagePolicy.queryMatches(query, previous: term) else { throw ServerError.message("Từ khóa đã đổi. Hãy tìm lại.") }
            let response = try await requestResponse(endpoint: "search3", parameters:
                SubsonicSearchParameters.make(query: term, page: .albums(searchAlbumOffset)))
            guard SearchPagePolicy.queryMatches(query, previous: term), activeSearchTerm == term else { throw ServerError.message("Từ khóa đã đổi. Hãy tìm lại.") }
            guard let search = response.searchResult3 else { throw ServerError.message("Máy chủ không trả trang search3 hợp lệ; hãy tìm lại.") }
            let page = search.album ?? []
            guard let merged = SubsonicSearchPaging.append(existing: albums, page: page, offset: searchAlbumOffset, pageSize: SubsonicSearchParameters.otherPageSize, id: { $0.id }) else {
                hasMoreSearchAlbums = false
                throw ServerError.message("Trang album không hợp lệ; giữ nguyên kết quả. Hãy tìm lại.")
            }
            albums = merged.items
            searchAlbumOffset = merged.offset
            hasMoreSearchAlbums = merged.hasMore
            if merged.reachedLimit { notice = "Đã đạt giới hạn 10.000 mục album server trả về; hãy thu hẹp từ khóa." }
        } catch { self.error = (error as? ServerError)?.description ?? "Không thể tải thêm album tìm kiếm." }
    }

    private func requestResponse(endpoint: String, parameters: [URLQueryItem]) async throws -> SubsonicResponse {
        let server = try validatedServer()
        let user = username.trimmingCharacters(in: .whitespacesAndNewlines)
        let secret = password
        guard !user.isEmpty, !secret.isEmpty else { throw ServerError.message("Nhập tài khoản và mật khẩu.") }
        discardPreviousConnectionIfChanged(server: server, user: user, secret: secret)
        let folder = SubsonicFolderPolicy.supports(endpoint) ? selectedMusicFolderID : nil
        if folder != nil { try requireSameConnection() }
        let scoped = SubsonicFolderPolicy.parameters(parameters, endpoint: endpoint, folder: folder)
        let url = try requestURL(server: server, user: user, password: secret, endpoint: endpoint, parameters: scoped)
        let data = try await BoundedHTTPData.get(url, maximum: 2_000_000)
        let decoded = try JSONDecoder().decode(SubsonicEnvelope.self, from: data).response
        guard decoded.status == "ok" else { throw ServerError.message(SubsonicDiagnostics.safeError(decoded.error?.code)) }
        guard (try? validatedServer()) == server,
              username.trimmingCharacters(in: .whitespacesAndNewlines) == user, password == secret,
              (!SubsonicFolderPolicy.supports(endpoint) || selectedMusicFolderID == folder) else {
            throw ServerError.message("Thông tin kết nối hoặc thư mục đã đổi. Hãy tải lại.")
        }
        rememberConnection(server: server, user: user, secret: secret)
        return decoded
    }

    func loadAlbums() async { await loadAlbumFilter(.order(albumOrder)) }

    func loadAlbumsByYear() async {
        guard let from = Int(albumYearFrom.trimmingCharacters(in: .whitespacesAndNewlines)),
              let to = Int(albumYearTo.trimmingCharacters(in: .whitespacesAndNewlines)),
              (1...9999).contains(from), (1...9999).contains(to) else {
            error = "Nhập năm từ 1 đến 9999."; return
        }
        await loadAlbumFilter(.years(from, to))
    }

    func loadAlbumsByGenre(_ genre: SubsonicGenre) async {
        do { try requireSameConnection() }
        catch { self.error = (error as? ServerError)?.description ?? "Hãy tải lại thể loại."; return }
        await loadAlbumFilter(.genre(genre.value))
    }

    private func loadAlbumFilter(_ filter: SubsonicAlbumFilter) async {
        guard !isLoading else { return }
        guard let parameters = filter.parameters(offset: 0) else { error = "Bộ lọc album không hợp lệ."; return }
        isLoading = true
        defer { isLoading = false }
        do {
            let response = try await requestResponse(endpoint: "getAlbumList2", parameters: parameters)
            let page = response.albumList2?.album ?? []
            albums = LibraryRules.unique(page, key: { $0.id })
            albumOffset = page.count
            activeAlbumFilter = filter
            hasMoreAlbums = SearchPagePolicy.hasMore(received: page.count, added: albums.count, pageSize: 50)
            artists = []
            albumSectionTitle = "Album · " + filter.title
            playlists = []
            activePlaylist = nil
            activePlaylistEntries = []
            resetSearchPagination()
            results = []
            resultTitle = "Kết quả tìm kiếm"
        } catch {
            self.error = (error as? ServerError)?.description ?? "Không thể tải album. Kiểm tra kết nối và máy chủ."
        }
    }

    func loadMoreAlbums() async {
        guard !isLoading, hasMoreAlbums, let filter = activeAlbumFilter,
              let parameters = filter.parameters(offset: albumOffset) else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            try requireSameConnection()
            let response = try await requestResponse(endpoint: "getAlbumList2", parameters: parameters)
            let next = response.albumList2?.album ?? []
            albumOffset += next.count
            let previousCount = albums.count
            albums = LibraryRules.unique(albums + next, key: { $0.id })
            hasMoreAlbums = SearchPagePolicy.hasMore(received: next.count, added: albums.count - previousCount, pageSize: 50)
        } catch {
            self.error = (error as? ServerError)?.description ?? "Không thể tải thêm album. Kiểm tra kết nối."
        }
    }

    func loadGenres() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let response = try await requestResponse(endpoint: "getGenres", parameters: [])
            genres = LibraryRules.unique((response.genres?.genre ?? []).filter { SubsonicGenrePolicy.valid($0.value) }, key: { $0.value })
                .sorted { $0.value.localizedStandardCompare($1.value) == .orderedAscending }
        } catch {
            self.error = (error as? ServerError)?.description ?? "Không thể tải thể loại. Kiểm tra máy chủ và kết nối."
        }
    }

    func openGenre(_ genre: SubsonicGenre) async {
        guard !isLoading else { return }
        guard let parameters = SubsonicGenrePolicy.parameters(genre: genre.value, offset: 0) else { error = "Thể loại không hợp lệ."; return }
        isLoading = true
        defer { isLoading = false }
        do {
            try requireSameConnection()
            let response = try await requestResponse(endpoint: "getSongsByGenre", parameters: parameters)
            let page = response.songsByGenre?.song ?? []
            resetSearchPagination()
            results = uniqueSongs(page)
            activeGenre = genre.value
            genreOffset = page.count
            hasMoreGenreSongs = SearchPagePolicy.hasMore(received: page.count, added: results.count, pageSize: 50)
            resultTitle = "Thể loại · " + genre.value
            activePlaylist = nil
            activePlaylistEntries = []
        } catch {
            self.error = (error as? ServerError)?.description ?? "Không thể tải bài theo thể loại."
        }
    }

    func loadMoreGenreSongs() async {
        guard !isLoading, hasMoreGenreSongs, let genre = activeGenre,
              let parameters = SubsonicGenrePolicy.parameters(genre: genre, offset: genreOffset) else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            try requireSameConnection()
            let response = try await requestResponse(endpoint: "getSongsByGenre", parameters: parameters)
            let page = response.songsByGenre?.song ?? []
            let previousCount = results.count
            results = uniqueSongs(results + page)
            genreOffset += page.count
            hasMoreGenreSongs = SearchPagePolicy.hasMore(received: page.count, added: results.count - previousCount, pageSize: 50)
        } catch {
            self.error = (error as? ServerError)?.description ?? "Không thể tải thêm bài theo thể loại."
        }
    }

    func clearServerBookmarks() {
        serverBookmarksRequestID = nil
        serverBookmarks = []; serverBookmarksLoaded = false; serverBookmarksSummary = ""
    }

    func loadServerBookmarks() async {
        guard !isLoading else { return }
        clearServerBookmarks()
        isLoading = true
        defer { isLoading = false }
        do {
            let server = try validatedServer()
            let user = username.trimmingCharacters(in: .whitespacesAndNewlines)
            discardPreviousConnectionIfChanged(server: server, user: user, secret: password)
            let requestID = UUID()
            serverBookmarksRequestID = requestID
            let response = try await requestResponse(endpoint: "getBookmarks", parameters: [])
            guard serverBookmarksRequestID == requestID else { return }
            guard let bookmarks = response.bookmarks else { throw ServerError.message("Máy chủ không trả danh sách dấu vị trí.") }
            let plan = SubsonicBookmarkPolicy.supported(bookmarks.bookmark?.items ?? [])
            serverBookmarks = plan.entries
            serverBookmarksSummary = "Bỏ qua \(plan.skipped) mục không hỗ trợ, \(plan.omitted) mục vượt giới hạn."
            serverBookmarksLoaded = true
        } catch { self.error = (error as? ServerError)?.description ?? "Không tải được dấu vị trí; máy chủ có thể không hỗ trợ." }
    }

    func prepareServerBookmarkSave(library: LocalLibrary) -> ServerBookmarkSaveDraft? {
        do {
            guard !isLoading else { return nil }
            try requireSameConnection()
            guard let server = lastSuccessfulServer, let user = lastSuccessfulUser, let current = library.current,
                  let song = current.serverSongID, !song.isEmpty, song.utf8.count <= 2_000,
                  let key = current.serverFavoriteKey,
                  key == SubsonicQueueSavePolicy.sourceKey(server: server, user: user, songID: song),
                  let position = SubsonicQueueSavePolicy.milliseconds(library.position) else {
                throw ServerError.message("Chỉ lưu vị trí bài nhạc của máy chủ/tài khoản hiện tại; vị trí phải hợp lệ.")
            }
            return ServerBookmarkSaveDraft(trackID: current.id, songID: song, sourceKey: key, position: position, title: library.displayTitle(current))
        } catch { self.error = (error as? ServerError)?.description ?? "Không chuẩn bị được dấu vị trí."; return nil }
    }

    func saveServerBookmark(_ draft: ServerBookmarkSaveDraft, library: LocalLibrary) async {
        guard !isLoading else { return }
        do {
            try requireSameConnection()
            guard let server = lastSuccessfulServer, let user = lastSuccessfulUser,
                  let current = library.current, current.id == draft.trackID, current.serverSongID == draft.songID,
                  current.serverFavoriteKey == draft.sourceKey,
                  draft.sourceKey == SubsonicQueueSavePolicy.sourceKey(server: server, user: user, songID: draft.songID),
                  (0...604_800_000).contains(draft.position) else { throw ServerError.message("Bài hoặc kết nối đã đổi; chưa gửi.") }
            isLoading = true
            clearServerBookmarks()
            defer { isLoading = false }
            do {
                _ = try await requestResponse(endpoint: "createBookmark", parameters: [URLQueryItem(name: "id", value: draft.songID), URLQueryItem(name: "position", value: String(draft.position))])
                notice = "Máy chủ báo đã lưu dấu vị trí. Hãy tải lại danh sách để kiểm tra."
            } catch { self.error = "Không xác nhận được kết quả; máy chủ có thể đã ghi. Hãy tải lại dấu vị trí trước khi thử lại." }
        } catch { self.error = (error as? ServerError)?.description ?? "Không gửi được dấu vị trí." }
    }

    func prepareServerBookmarkDelete(_ bookmark: SubsonicBookmark) -> ServerBookmarkDeleteDraft? {
        guard !isLoading, serverBookmarks.contains(where: { $0.id == bookmark.id }),
              (try? requireSameConnection()) != nil, let draft = SubsonicBookmarkPolicy.deleteDraft(bookmark) else {
            error = "Không thể kiểm tra dấu này. Cần dấu hợp lệ có thời điểm thay đổi; hãy tải lại."; return nil
        }
        return draft
    }

    func deleteServerBookmark(_ draft: ServerBookmarkDeleteDraft) async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            try requireSameConnection()
            guard serverBookmarks.contains(where: { $0.id == draft.bookmarkID }) else {
                throw ServerError.message("Danh sách dấu đã thay đổi; chưa xóa.")
            }
            let response = try await requestResponse(endpoint: "getBookmarks", parameters: [])
            guard let collection = response.bookmarks,
                  serverBookmarks.contains(where: { $0.id == draft.bookmarkID }),
                  SubsonicBookmarkPolicy.matchesFresh(draft, fresh: collection.bookmark?.items ?? []) else {
                throw ServerError.message("Dấu không còn, bị trùng hoặc đã đổi trên máy chủ; chưa xóa. Hãy tải lại.")
            }
            try requireSameConnection()
            clearServerBookmarks()
            do {
                _ = try await requestResponse(endpoint: "deleteBookmark", parameters: [URLQueryItem(name: "id", value: draft.songID)])
                notice = "Máy chủ báo đã xóa dấu. Hãy tải lại danh sách để kiểm tra."
            } catch {
                self.error = "Không xác nhận được kết quả; máy chủ có thể đã xóa. Hãy tải lại trước khi thử lại."
            }
        } catch { self.error = (error as? ServerError)?.description ?? "Không kiểm tra được dấu trên máy chủ; chưa gửi yêu cầu xóa." }
    }

    func updateServerBookmark(_ request: ServerBookmarkEditRequest) async -> ServerBookmarkEditOutcome {
        guard !isLoading, (0...604_800_000).contains(request.milliseconds),
              ServerBookmarkEditPolicy.validComment(request.comment) else { return .stale }
        isLoading = true
        defer { isLoading = false }
        do {
            try requireSameConnection()
            guard let server = lastSuccessfulServer, let user = lastSuccessfulUser, let secret = lastSuccessfulPassword,
                  serverBookmarks.contains(where: { $0.id == request.original.bookmarkID }) else { return .stale }
            let parameters = [URLQueryItem(name: "id", value: request.original.songID),
                              URLQueryItem(name: "position", value: String(request.milliseconds)),
                              URLQueryItem(name: "comment", value: request.comment)]
            let previewURL = try requestURL(server: server, user: user, password: secret, endpoint: "createBookmark", parameters: parameters)
            guard previewURL.absoluteString.utf8.count <= SubsonicQueueSavePolicy.maximumURLBytes else { return .requestTooLong }
            let response = try await requestResponse(endpoint: "getBookmarks", parameters: [])
            guard let collection = response.bookmarks,
                  serverBookmarks.contains(where: { $0.id == request.original.bookmarkID }),
                  SubsonicBookmarkPolicy.matchesFresh(request.original, fresh: collection.bookmark?.items ?? []) else { return .stale }
            try requireSameConnection()
            clearServerBookmarks()
            do {
                _ = try await requestResponse(endpoint: "createBookmark", parameters: parameters)
                return .updated
            } catch { return .uncertain }
        } catch { return .checkFailed }
    }

    func prepareServerBookmarkOpen(_ bookmark: SubsonicBookmark, library: LocalLibrary) -> ServerBookmarkOpenDraft? {
        guard !isLoading, serverBookmarks.contains(where: { $0.id == bookmark.id }), bookmark.playable,
              (try? requireSameConnection()) != nil else { return nil }
        return ServerBookmarkOpenDraft(bookmarkID: bookmark.id, previousQueue: library.queue.map(\.id),
                                       previousCurrent: library.current?.id, previousShuffle: library.shuffle, bitrate: maxBitrate)
    }

    func openServerBookmark(_ draft: ServerBookmarkOpenDraft, library: LocalLibrary) -> Bool {
        guard !isLoading, library.queue.map(\.id) == draft.previousQueue, library.current?.id == draft.previousCurrent,
              library.shuffle == draft.previousShuffle, maxBitrate == draft.bitrate,
              let bookmark = serverBookmarks.first(where: { $0.id == draft.bookmarkID }), bookmark.playable,
              let song = bookmark.entry?.song else { error = "Hàng đợi, dấu vị trí hoặc kết nối đã đổi; chưa mở."; return false }
        do {
            let pairs = try makeServerTracks([song])
            guard let first = pairs.first else { throw ServerError.message("Không tạo được luồng.") }
            library.metadata[first.0.id] = first.1
            guard library.openServerQueueAtSavedPosition([first.0], index: 0, seconds: bookmark.seconds) else { throw ServerError.message("Không mở được dấu vị trí.") }
            return true
        } catch { self.error = (error as? ServerError)?.description ?? "Không mở được dấu vị trí."; return false }
    }

    func clearServerResumeCandidate() { serverResumeCandidate = nil }

    func clearNowPlaying() {
        nowPlayingRequestID = nil
        nowPlayingEntries = []
        nowPlayingLoaded = false
        nowPlayingTruncated = false
    }

    func loadNowPlaying() async {
        guard !isLoading else { return }
        isLoading = true
        clearNowPlaying()
        defer { isLoading = false }
        do {
            let server = try validatedServer()
            let user = username.trimmingCharacters(in: .whitespacesAndNewlines)
            let secret = password
            discardPreviousConnectionIfChanged(server: server, user: user, secret: secret)
            let requestID = UUID()
            nowPlayingRequestID = requestID
            let response = try await requestResponse(endpoint: "getNowPlaying", parameters: [])
            guard nowPlayingRequestID == requestID else { return }
            guard let collection = response.nowPlaying else { throw ServerError.message("Máy chủ không trả dữ liệu đang phát.") }
            let limited = SubsonicNowPlayingPolicy.limit(collection.entry?.items ?? [])
            nowPlayingEntries = limited.entries
            nowPlayingTruncated = limited.truncated
            nowPlayingLoaded = true
        } catch {
            self.error = (error as? ServerError)?.description ?? "Không thể tải trạng thái đang phát. Máy chủ có thể không hỗ trợ hoặc từ chối quyền."
        }
    }

    private func queueSaveItems(_ library: LocalLibrary) -> [ServerQueueSaveItem] {
        library.queue.map { ServerQueueSaveItem(trackID: $0.id, songID: $0.serverSongID, sourceKey: $0.serverFavoriteKey) }
    }

    func prepareServerQueueSave(library: LocalLibrary) -> ServerQueueSaveDraft? {
        do {
            guard !isLoading else { return nil }
            try requireSameConnection()
            guard let server = lastSuccessfulServer, let user = lastSuccessfulUser, let current = library.current else {
                throw ServerError.message("Hãy kết nối và chọn bài đang phát.")
            }
            let items = queueSaveItems(library)
            guard SubsonicQueueSavePolicy.eligible(items: items, current: current.id, server: server, user: user),
                  SubsonicQueueSavePolicy.milliseconds(library.position) != nil else {
                throw ServerError.message("Cần 1–100 bài nhạc từ đúng tài khoản/máy chủ, vị trí hợp lệ và bài hiện tại không lặp ID. Không hỗ trợ nhạc trên máy, podcast hoặc hàng đợi trộn nguồn.")
            }
            return ServerQueueSaveDraft(items: items, currentTrackID: current.id, shuffle: library.shuffle, title: library.displayTitle(current))
        } catch { self.error = (error as? ServerError)?.description ?? "Không thể chuẩn bị lưu hàng đợi."; return nil }
    }

    func saveServerQueue(_ draft: ServerQueueSaveDraft, library: LocalLibrary) async {
        guard !isLoading else { return }
        do {
            try requireSameConnection()
            guard let server = lastSuccessfulServer, let user = lastSuccessfulUser, let secret = lastSuccessfulPassword,
                  library.current?.id == draft.currentTrackID, library.shuffle == draft.shuffle,
                  queueSaveItems(library) == draft.items,
                  SubsonicQueueSavePolicy.eligible(items: draft.items, current: draft.currentTrackID, server: server, user: user),
                  let parameters = SubsonicQueueSavePolicy.parameters(items: draft.items, current: draft.currentTrackID, position: library.position) else {
                throw ServerError.message("Hàng đợi, bài hiện tại, shuffle hoặc kết nối đã thay đổi; chưa gửi yêu cầu.")
            }
            let previewURL = try requestURL(server: server, user: user, password: secret, endpoint: "savePlayQueue", parameters: parameters)
            guard previewURL.absoluteString.utf8.count <= SubsonicQueueSavePolicy.maximumURLBytes else {
                throw ServerError.message("Hàng đợi tạo yêu cầu quá dài; không gửi lên máy chủ.")
            }
            isLoading = true
            serverResumeCandidate = nil
            defer { isLoading = false }
            do {
                _ = try await requestResponse(endpoint: "savePlayQueue", parameters: parameters)
                notice = "Máy chủ đã báo lưu hàng đợi. Thứ tự là thứ tự đang hiển thị; shuffle không được lưu."
            } catch {
                self.error = "Không xác nhận được kết quả. Máy chủ có thể đã lưu trước khi mất kết nối; hãy đọc lại hàng đợi máy chủ trước khi thử lại."
            }
        } catch { self.error = (error as? ServerError)?.description ?? "Chưa thể gửi yêu cầu lưu hàng đợi." }
    }

    func loadSavedServerQueue() async {
        guard !isLoading else { return }
        serverResumeCandidate = nil
        isLoading = true
        defer { isLoading = false }
        do {
            let response = try await requestResponse(endpoint: "getPlayQueue", parameters: [])
            guard let saved = response.playQueue else { throw ServerError.message("Máy chủ không trả hàng đợi đã lưu.") }
            let plan = SubsonicSavedQueuePolicy.plan(saved)
            serverResumeCandidate = ServerQueueResumePolicy.candidate(plan)
            results = plan.songs
            resultTitle = "Hàng đợi lưu trên máy chủ"
            resetSearchPagination()
            artists = []; albums = []; playlists = []
            hasMoreAlbums = false; albumOffset = 0; activeAlbumFilter = nil; albumSectionTitle = "Album"
            activePlaylist = nil; activePlaylistEntries = []
            let current: String
            if let title = plan.currentTitle {
                let position = plan.positionSeconds.map { " · vị trí máy chủ báo \($0) giây" } ?? " · không có vị trí hợp lệ"
                let duplicate = plan.currentMatches > 1 ? " · ID xuất hiện nhiều lần, không xác định chính xác mục" : ""
                current = "Bài máy chủ đánh dấu: \(String(title.prefix(200)))\(position)\(duplicate). "
            } else { current = "Không tìm thấy bài máy chủ đánh dấu trong kết quả được giữ. " }
            notice = "Đã nạp \(plan.songs.count) bài, bỏ qua \(plan.unsupported) mục không hỗ trợ và \(plan.omitted) mục vượt giới hạn. " + current + "Có thể chọn bài để phát từ đầu hoặc xem trước khôi phục vị trí nếu khả dụng. Không sửa hàng đợi trên máy chủ."
        } catch {
            self.error = (error as? ServerError)?.description ?? "Không thể đọc hàng đợi lưu trên máy chủ; máy chủ có thể không hỗ trợ hoặc từ chối quyền."
        }
    }

    func makeServerQueueResumeDraft(library: LocalLibrary) -> ServerQueueResumeDraft? {
        guard !isLoading, resultTitle == "Hàng đợi lưu trên máy chủ", let candidate = serverResumeCandidate,
              candidate.songIDs == results.map(\.id), (try? requireSameConnection()) != nil else { return nil }
        return ServerQueueResumeDraft(candidate: candidate, previousQueue: library.queue.map(\.id),
                                      previousCurrent: library.current?.id, previousShuffle: library.shuffle, bitrate: maxBitrate)
    }

    func resumeSavedServerQueue(_ draft: ServerQueueResumeDraft, into library: LocalLibrary) -> Bool {
        guard !isLoading, resultTitle == "Hàng đợi lưu trên máy chủ",
              ServerQueueResumePolicy.valid(draft, candidate: serverResumeCandidate, songIDs: results.map(\.id),
                                            queue: library.queue.map(\.id), current: library.current?.id,
                                            shuffle: library.shuffle, bitrate: maxBitrate) else {
            error = "Hàng đợi, kết nối hoặc danh sách đã thay đổi; chưa khôi phục. Hãy tải và xem trước lại."
            return false
        }
        do {
            let pairs = try tracks()
            guard pairs.indices.contains(draft.candidate.currentIndex) else { throw ServerError.message("Bài máy chủ lưu không còn trong danh sách.") }
            publishMetadata(pairs, into: library)
            guard library.openServerQueueAtSavedPosition(pairs.map { $0.0 }, index: draft.candidate.currentIndex,
                                                         seconds: Double(draft.candidate.position)) else {
                throw ServerError.message("Không thể khôi phục hàng đợi này.")
            }
            return true
        } catch { self.error = (error as? ServerError)?.description ?? "Không thể khôi phục hàng đợi máy chủ."; return false }
    }

    func loadRandomSongs() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let response = try await requestResponse(endpoint: "getRandomSongs", parameters: [URLQueryItem(name: "size", value: "50")])
            results = uniqueSongs(response.randomSongs?.song ?? [])
            resultTitle = "Bài hát ngẫu nhiên"
            resetSearchPagination()
            artists = []
            albums = []
            hasMoreAlbums = false
            albumOffset = 0
            albumSectionTitle = "Album"
            playlists = []
            activePlaylist = nil
            activePlaylistEntries = []
        } catch {
            self.error = (error as? ServerError)?.description ?? "Không thể tải bài ngẫu nhiên. Kiểm tra máy chủ và kết nối."
        }
    }

    func loadRecommendations(_ kind: SubsonicRecommendations, title: String) async {
        guard !isLoading else { return }
        guard let parameters = kind.parameters else { error = "Không có thông tin nghệ sĩ hợp lệ."; return }
        isLoading = true
        defer { isLoading = false }
        do {
            try requireSameConnection()
            let response = try await requestResponse(endpoint: kind.endpoint, parameters: parameters)
            let collection: SubsonicRecommendedSongs?
            switch kind {
            case .similar: collection = response.similarSongs2
            case .top: collection = response.topSongs
            }
            guard let collection = collection else { throw ServerError.message("Máy chủ không trả danh sách đề xuất cho yêu cầu này.") }
            resetSearchPagination()
            results = uniqueSongs(Array((collection.song ?? []).prefix(50)))
            resultTitle = title
            activePlaylist = nil
            activePlaylistEntries = []
            if results.isEmpty { notice = "Máy chủ không tìm thấy bài phù hợp." }
        } catch {
            self.error = (error as? ServerError)?.description ?? "Không thể tải đề xuất. Máy chủ có thể không hỗ trợ tính năng này."
        }
    }

    func loadStarred() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let response = try await requestResponse(endpoint: "getStarred2", parameters: [])
            resetSearchPagination()
            results = uniqueSongs(response.starred2?.song ?? [])
            resultTitle = "Bài hát yêu thích"
            artists = LibraryRules.unique(response.starred2?.artist ?? [], key: { $0.id }).map { artist in
                var copy = artist; copy.starred = copy.starred ?? "starred"; return copy
            }
            albums = LibraryRules.unique(response.starred2?.album ?? [], key: { $0.id }).map { album in
                var copy = album; copy.starred = copy.starred ?? "starred"; return copy
            }
            hasMoreAlbums = false
            albumOffset = 0
            activeAlbumFilter = nil
            albumSectionTitle = "Album yêu thích"
            playlists = []
            activePlaylist = nil
            activePlaylistEntries = []
        } catch {
            self.error = (error as? ServerError)?.description ?? "Không thể tải mục yêu thích. Kiểm tra máy chủ và kết nối."
        }
    }

    func setCollectionStarred(_ target: SubsonicFavoriteTarget, starred: Bool) async {
        guard !isLoading else { return }
        guard let parameter = target.parameter else { error = "ID không hợp lệ."; return }
        isLoading = true
        defer { isLoading = false }
        do {
            try requireSameConnection()
            switch target {
            case .artist(let id):
                guard artists.contains(where: { $0.id == id }) else { throw ServerError.message("Nghệ sĩ không còn trong danh sách. Hãy tải lại.") }
            case .album(let id):
                guard albums.contains(where: { $0.id == id }) else { throw ServerError.message("Album không còn trong danh sách. Hãy tải lại.") }
            }
            _ = try await requestResponse(endpoint: starred ? "star" : "unstar", parameters: [parameter])
            switch target {
            case .artist(let id):
                for index in artists.indices where artists[index].id == id { artists[index].starred = starred ? "starred" : nil }
            case .album(let id):
                for index in albums.indices where albums[index].id == id { albums[index].starred = starred ? "starred" : nil }
            }
            notice = starred ? "Đã đánh dấu yêu thích trên máy chủ." : "Đã bỏ yêu thích trên máy chủ. Hãy tải lại danh sách yêu thích để cập nhật."
        } catch {
            self.error = (error as? ServerError)?.description ?? "Không thể cập nhật yêu thích trên máy chủ. Hãy tải lại trạng thái."
        }
    }

    func loadArtists() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let response = try await requestResponse(endpoint: "getArtists", parameters: [])
            artists = LibraryRules.unique((response.artists?.index ?? []).flatMap { $0.artist ?? [] }, key: { $0.id })
            albums = []
            hasMoreAlbums = false
            albumOffset = 0
            albumSectionTitle = "Album"
            playlists = []
            resetSearchPagination()
            results = []
            activePlaylist = nil
            activePlaylistEntries = []
            resultTitle = "Kết quả tìm kiếm"
        } catch {
            self.error = (error as? ServerError)?.description ?? "Không thể tải nghệ sĩ. Kiểm tra kết nối và máy chủ."
        }
    }

    func loadArtistInfo(_ artist: SubsonicArtist) async {
        guard !isLoading, artists.contains(where: { $0.id == artist.id }) else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            try requireSameConnection()
            let response = try await requestResponse(endpoint: "getArtistInfo2", parameters: [URLQueryItem(name: "id", value: artist.id), URLQueryItem(name: "count", value: "0")])
            guard let info = response.artistInfo2 else { throw ServerError.message("Máy chủ không cung cấp thông tin nghệ sĩ.") }
            collectionInfo = SubsonicCollectionInfo(title: String(artist.name.prefix(300)), kind: "Nghệ sĩ",
                text: SubsonicCollectionInfoPolicy.cleanText(info.biography), musicBrainzID: SubsonicCollectionInfoPolicy.musicBrainzID(info.musicBrainzId))
        } catch { self.error = (error as? ServerError)?.description ?? "Không thể tải thông tin nghệ sĩ." }
    }

    func loadAlbumInfo(_ album: SubsonicAlbum) async {
        guard !isLoading, albums.contains(where: { $0.id == album.id }) else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            try requireSameConnection()
            let response = try await requestResponse(endpoint: "getAlbumInfo2", parameters: [URLQueryItem(name: "id", value: album.id)])
            guard let info = response.albumInfo else { throw ServerError.message("Máy chủ không cung cấp thông tin album.") }
            collectionInfo = SubsonicCollectionInfo(title: String(album.name.prefix(300)), kind: "Album",
                text: SubsonicCollectionInfoPolicy.cleanText(info.notes), musicBrainzID: SubsonicCollectionInfoPolicy.musicBrainzID(info.musicBrainzId))
        } catch { self.error = (error as? ServerError)?.description ?? "Không thể tải thông tin album." }
    }

    func openArtist(_ artist: SubsonicArtist) async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            try requireSameConnection()
            let response = try await requestResponse(endpoint: "getArtist", parameters: [URLQueryItem(name: "id", value: artist.id)])
            guard let content = response.artist, SubsonicRecentSearch.matchesResponseID(requested: artist.id, returned: content.id),
                  (content.album?.count ?? 0) <= 10_000 else { throw ServerError.message("Nghệ sĩ không còn, ID không khớp hoặc vượt 10.000 album.") }
            if let term = activeSearchTerm, SearchPagePolicy.queryMatches(query, previous: term), artists.contains(where: { $0.id == artist.id }) {
                recordRecent(kind: .artist, id: artist.id, title: artist.name, byline: nil)
            }
            albums = LibraryRules.unique(content.album ?? [], key: { $0.id })
            hasMoreAlbums = false
            albumOffset = 0
            albumSectionTitle = "Album · " + artist.name
            playlists = []
            resetSearchPagination()
            results = []
            activePlaylist = nil
            activePlaylistEntries = []
        } catch {
            self.error = (error as? ServerError)?.description ?? "Không thể tải nghệ sĩ. Kiểm tra kết nối và máy chủ."
        }
    }

    /// Nạp lại mục gần đây từ đúng kết nối; không tự phát và không tự tải file.
    func openRecentSearchItem(_ item: SubsonicRecentItem) async {
        guard !isLoading, recentSearchItems.contains(item) else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            try requireSameConnection()
            let endpoint: String
            var freshPlaylists: [SubsonicPlaylist] = []
            if item.id.kind == .playlist {
                let listing = try await requestResponse(endpoint: "getPlaylists", parameters: [])
                guard let serverList = listing.playlists?.playlist, serverList.count <= 10_000,
                      recentSearchItems.contains(item) else { throw ServerError.message("Không thể kiểm tra danh sách playlist; chưa mở.") }
                freshPlaylists = serverList
            }
            switch item.id.kind { case .song: endpoint = "getSong"; case .album: endpoint = "getAlbum"; case .artist: endpoint = "getArtist"; case .playlist: endpoint = "getPlaylist" }
            let response = try await requestResponse(endpoint: endpoint, parameters: [URLQueryItem(name: "id", value: item.id.itemID)])
            guard recentSearchItems.contains(item) else { throw ServerError.message("Mục gần đây hoặc kết nối đã thay đổi; chưa mở.") }
            switch item.id.kind {
            case .song:
                guard let song = response.song, song.id == item.id.itemID else { throw ServerError.message("Bài không còn hoặc máy chủ trả sai ID.") }
                resetSearchPagination(); activePlaylist = nil; activePlaylistEntries = []
                results = [song]; resultTitle = "Bài gần đây · " + item.title
            case .album:
                guard let album = response.album, SubsonicRecentSearch.matchesResponseID(requested: item.id.itemID, returned: album.id), (album.song?.count ?? 0) <= 10_000 else { throw ServerError.message("Album không còn hoặc vượt giới hạn 10.000 bài.") }
                resetSearchPagination(); activePlaylist = nil; activePlaylistEntries = []
                results = uniqueSongs(album.song ?? []); resultTitle = "Album gần đây · " + item.title
            case .artist:
                guard let artist = response.artist, SubsonicRecentSearch.matchesResponseID(requested: item.id.itemID, returned: artist.id), (artist.album?.count ?? 0) <= 10_000 else { throw ServerError.message("Nghệ sĩ không còn hoặc vượt giới hạn 10.000 album.") }
                resetSearchPagination(); activePlaylist = nil; activePlaylistEntries = []; results = []
                albums = LibraryRules.unique(artist.album ?? [], key: { $0.id })
                hasMoreAlbums = false; albumOffset = 0; albumSectionTitle = "Nghệ sĩ gần đây · " + item.title
            case .playlist:
                guard let content = response.playlist,
                      let index = SubsonicRecentSearch.playlistIndex(requested: item.id.itemID, playlistIDs: freshPlaylists.map(\.id),
                          returned: content.id, entryCount: content.entry?.count ?? 0) else {
                    throw ServerError.message("Playlist không còn, ID không khớp, mơ hồ hoặc vượt giới hạn 10.000 bài.")
                }
                let current = freshPlaylists[index]
                playlists = LibraryRules.unique(freshPlaylists, key: { $0.id })
                activePlaylist = current; activePlaylistEntries = content.entry ?? []
                resetSearchPagination(); results = activePlaylistEntries; resultTitle = current.name
            }
            if let updated = SubsonicRecentSearch.record(item, existing: recentSearchItems) { recentSearchItems = updated }
        } catch { self.error = (error as? ServerError)?.description ?? "Không thể mở mục gần đây; kiểm tra máy chủ và kết nối." }
    }

    private func requireSameConnection() throws {
        let currentServer = try validatedServer()
        let user = username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard currentServer == lastSuccessfulServer, user == lastSuccessfulUser, password == lastSuccessfulPassword else {
            throw ServerError.message("Thông tin kết nối đã thay đổi. Hãy tải lại danh sách từ máy chủ hiện tại.")
        }
    }

    func openAlbum(_ album: SubsonicAlbum) async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            try requireSameConnection()
            let response = try await requestResponse(endpoint: "getAlbum", parameters: [URLQueryItem(name: "id", value: album.id)])
            guard let content = response.album, SubsonicRecentSearch.matchesResponseID(requested: album.id, returned: content.id),
                  (content.song?.count ?? 0) <= 10_000 else { throw ServerError.message("Album không còn, ID không khớp hoặc vượt 10.000 bài.") }
            if let term = activeSearchTerm, SearchPagePolicy.queryMatches(query, previous: term), albums.contains(where: { $0.id == album.id }) {
                recordRecent(kind: .album, id: album.id, title: album.name, byline: album.artist)
            }
            activePlaylist = nil
            activePlaylistEntries = []
            resetSearchPagination()
            results = uniqueSongs(content.song ?? [])
            resultTitle = album.name
        } catch {
            self.error = (error as? ServerError)?.description ?? "Không thể tải album. Kiểm tra kết nối và máy chủ."
        }
    }

    func loadPodcastChannels() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let response = try await requestResponse(endpoint: "getPodcasts", parameters: [URLQueryItem(name: "includeEpisodes", value: "false")])
            guard let podcasts = response.podcasts else { throw ServerError.message("Máy chủ không cung cấp danh sách podcast.") }
            let valid = LibraryRules.unique((podcasts.channel?.items ?? []).filter(\.valid), key: { $0.id })
            podcastChannels = Array(valid.prefix(2_000))
            podcastEpisodes = []
            activePodcast = nil
            if valid.count > 2_000 { notice = "Chỉ hiện 2.000 kênh đầu tiên." }
        } catch { self.error = (error as? ServerError)?.description ?? "Không thể tải podcast từ máy chủ." }
    }

    func openPodcast(_ channel: SubsonicPodcastChannel) async {
        guard !isLoading, podcastChannels.contains(where: { $0.id == channel.id }) else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            try requireSameConnection()
            let response = try await requestResponse(endpoint: "getPodcasts", parameters: [URLQueryItem(name: "includeEpisodes", value: "true"), URLQueryItem(name: "id", value: channel.id)])
            guard let returned = response.podcasts?.channel?.items.first(where: { $0.id == channel.id }) else {
                throw ServerError.message("Máy chủ không trả kênh đã chọn.")
            }
            let episodes = returned.episode?.items ?? []
            activePodcast = channel
            podcastEpisodes = Array(episodes.prefix(10_000))
            if episodes.count > 10_000 { notice = "Chỉ hiện 10.000 tập đầu tiên." }
        } catch { self.error = (error as? ServerError)?.description ?? "Không thể tải tập podcast." }
    }

    func podcastProgressID(_ episode: SubsonicPodcastEpisode) -> String? {
        guard (try? requireSameConnection()) != nil, let channel = activePodcast,
              podcastEpisodes.contains(where: { $0.id == episode.id }), episode.playable(channel: channel.id),
              let server = lastSuccessfulServer, let user = lastSuccessfulUser else { return nil }
        return PodcastProgress.identifier(server: server, user: user, channel: channel.id, episode: episode.id)
    }

    func playPodcastEpisode(_ episode: SubsonicPodcastEpisode, resumeSaved: Bool, into library: LocalLibrary) -> Bool {
        do {
            try requireSameConnection()
            guard let channel = activePodcast, podcastEpisodes.contains(where: { $0.id == episode.id }),
                  episode.playable(channel: channel.id), let streamID = episode.streamId,
                  let server = lastSuccessfulServer, let user = lastSuccessfulUser, let secret = lastSuccessfulPassword else {
                throw ServerError.message("Tập không còn hoặc chưa sẵn sàng phát.")
            }
            var params = [URLQueryItem(name: "id", value: streamID)]
            if maxBitrate > 0 { params.append(URLQueryItem(name: "maxBitRate", value: String(maxBitrate))) }
            let url = try requestURL(server: server, user: user, password: secret, endpoint: "stream", parameters: params)
            let id = PodcastProgress.identifier(server: server, user: user, channel: channel.id, episode: episode.id)
            let track = Track(url: url, stableID: id)
            let saved = library.podcastProgress[id]
            if resumeSaved && (saved == nil || saved == 0) { throw ServerError.message("Không còn vị trí đã lưu cho tập này.") }
            library.metadata[track.id] = TrackMetadata(title: episode.displayName, artist: channel.displayName, album: "Podcast", artwork: nil)
            if resumeSaved, let saved = saved {
                guard library.openPodcastAtSavedPosition(track, seconds: saved) else { throw ServerError.message("Không thể mở vị trí đã lưu.") }
            } else { library.play(track, in: [track]) }
            return true
        } catch { self.error = (error as? ServerError)?.description ?? "Không thể phát tập podcast."; return false }
    }

    func loadPlaylists() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let response = try await requestResponse(endpoint: "getPlaylists", parameters: [])
            playlists = LibraryRules.unique(response.playlists?.playlist ?? [], key: { $0.id })
            albums = []
            hasMoreAlbums = false
            albumOffset = 0
            artists = []
            albumSectionTitle = "Album"
            activePlaylist = nil
            activePlaylistEntries = []
            resetSearchPagination()
            results = []
            resultTitle = "Kết quả tìm kiếm"
        } catch {
            self.error = (error as? ServerError)?.description ?? "Không thể tải playlist. Kiểm tra kết nối và máy chủ."
        }
    }

    func openPlaylist(_ playlist: SubsonicPlaylist) async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            try requireSameConnection()
            let response = try await requestResponse(endpoint: "getPlaylist", parameters: [URLQueryItem(name: "id", value: playlist.id)])
            guard let content = response.playlist,
                  SubsonicRecentSearch.playlistIndex(requested: playlist.id, playlistIDs: playlists.map(\.id), returned: content.id, entryCount: content.entry?.count ?? 0) != nil else {
                throw ServerError.message("Playlist không còn, ID không khớp, mơ hồ hoặc vượt giới hạn 10.000 bài.")
            }
            let entries = content.entry ?? []
            recordRecent(kind: .playlist, id: playlist.id, title: playlist.name, byline: playlist.owner)
            activePlaylist = playlist
            activePlaylistEntries = entries
            resetSearchPagination()
            results = entries
            resultTitle = playlist.name
        } catch {
            self.error = (error as? ServerError)?.description ?? "Không thể tải playlist. Kiểm tra kết nối và máy chủ."
        }
    }

    func removeFromActivePlaylist(_ song: SubsonicSong) async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            try requireSameConnection()
            guard let playlist = activePlaylist else { throw ServerError.message("Hãy mở lại playlist trước.") }
            // Tải lại ngay trước thao tác để chỉ số không dựa vào kết quả cũ.
            let fresh = try await requestResponse(endpoint: "getPlaylist", parameters: [URLQueryItem(name: "id", value: playlist.id)])
            let entries = fresh.playlist?.entry ?? []
            guard let index = entries.firstIndex(where: { $0.id == song.id }) else {
                throw ServerError.message("Bài không còn trong playlist trên máy chủ.")
            }
            try requireSameConnection()
            _ = try await requestResponse(endpoint: "updatePlaylist", parameters: [
                URLQueryItem(name: "playlistId", value: playlist.id),
                URLQueryItem(name: "songIndexToRemove", value: String(index))
            ])
            let refreshed = try await requestResponse(endpoint: "getPlaylist", parameters: [URLQueryItem(name: "id", value: playlist.id)])
            activePlaylistEntries = refreshed.playlist?.entry ?? []
            resetSearchPagination()
            results = activePlaylistEntries
            notice = "Đã gỡ một lần xuất hiện của bài khỏi playlist máy chủ."
        } catch {
            self.error = (error as? ServerError)?.description ?? "Không thể gỡ bài hoặc tải lại playlist. Kiểm tra playlist trước khi thử lại."
        }
    }

    func createPlaylist(named name: String) async {
        guard !isLoading else { return }
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { error = "Nhập tên playlist."; return }
        isLoading = true
        defer { isLoading = false }
        do {
            _ = try await requestResponse(endpoint: "createPlaylist", parameters: [URLQueryItem(name: "name", value: clean)])
            let response = try await requestResponse(endpoint: "getPlaylists", parameters: [])
            playlists = LibraryRules.unique(response.playlists?.playlist ?? [], key: { $0.id })
            albums = []
            hasMoreAlbums = false
            albumOffset = 0
            artists = []
            albumSectionTitle = "Album"
            activePlaylist = nil
            activePlaylistEntries = []
            resetSearchPagination()
            results = []
            resultTitle = "Kết quả tìm kiếm"
            notice = "Đã tạo playlist trên máy chủ."
        } catch {
            self.error = (error as? ServerError)?.description ?? "Không thể tạo hoặc tải lại playlist. Kiểm tra máy chủ trước khi thử lại."
        }
    }

    func renamePlaylist(_ playlist: SubsonicPlaylist, to name: String) async {
        guard !isLoading else { return }
        guard let clean = PlaylistPolicy.name(name) else { error = "Nhập tên playlist."; return }
        isLoading = true
        defer { isLoading = false }
        do {
            try requireSameConnection()
            guard playlists.contains(where: { $0.id == playlist.id }) else {
                throw ServerError.message("Playlist không còn trong danh sách. Hãy tải lại.")
            }
            _ = try await requestResponse(endpoint: "updatePlaylist", parameters: [
                URLQueryItem(name: "playlistId", value: playlist.id), URLQueryItem(name: "name", value: clean)
            ])
            if activePlaylist?.id == playlist.id {
                activePlaylist = SubsonicPlaylist(id: playlist.id, name: clean, songCount: playlist.songCount, owner: playlist.owner)
                resultTitle = clean
            }
            let refreshed = try await requestResponse(endpoint: "getPlaylists", parameters: [])
            playlists = LibraryRules.unique(refreshed.playlists?.playlist ?? [], key: { $0.id })
            notice = "Đã đổi tên playlist trên máy chủ."
        } catch {
            self.error = (error as? ServerError)?.description ?? "Không thể đổi tên hoặc tải lại playlist. Kiểm tra máy chủ trước khi thử lại."
        }
    }

    func deletePlaylist(_ playlist: SubsonicPlaylist) async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            try requireSameConnection()
            guard playlists.contains(where: { $0.id == playlist.id }) else {
                throw ServerError.message("Playlist không còn trong danh sách. Hãy tải lại.")
            }
            _ = try await requestResponse(endpoint: "deletePlaylist", parameters: [URLQueryItem(name: "id", value: playlist.id)])
            playlists.removeAll { $0.id == playlist.id }
            if activePlaylist?.id == playlist.id {
                activePlaylist = nil
                activePlaylistEntries = []
                results = []
                resultTitle = "Kết quả tìm kiếm"
                resetSearchPagination()
            }
            let refreshed = try await requestResponse(endpoint: "getPlaylists", parameters: [])
            playlists = LibraryRules.unique(refreshed.playlists?.playlist ?? [], key: { $0.id })
            notice = "Đã xóa playlist trên máy chủ; các tệp nhạc không bị xóa."
        } catch {
            self.error = (error as? ServerError)?.description ?? "Không thể xóa hoặc tải lại playlist. Kiểm tra máy chủ trước khi thử lại."
        }
    }

    func choosePlaylist(for song: SubsonicSong) async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            try requireSameConnection()
            let response = try await requestResponse(endpoint: "getPlaylists", parameters: [])
            playlists = LibraryRules.unique(response.playlists?.playlist ?? [], key: { $0.id })
            guard !playlists.isEmpty else { notice = "Chưa có playlist trên máy chủ."; return }
            playlistChoiceSong = song
            showPlaylistChoices = true
        } catch {
            self.error = (error as? ServerError)?.description ?? "Không thể tải danh sách playlist."
        }
    }

    func choosePlaylistForVisibleBatch() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            try requireSameConnection()
            let batch = SubsonicPlaylistBatch.plan(results.map(\.id))
            guard !batch.ids.isEmpty else { throw ServerError.message("Không có bài hợp lệ trong danh sách đang hiện.") }
            let response = try await requestResponse(endpoint: "getPlaylists", parameters: [])
            playlists = LibraryRules.unique(response.playlists?.playlist ?? [], key: { $0.id })
            guard !playlists.isEmpty else { notice = "Chưa có playlist trên máy chủ."; return }
            pendingPlaylistBatch = batch
            showBatchPlaylistChoices = true
        } catch { self.error = (error as? ServerError)?.description ?? "Không thể tải danh sách playlist." }
    }

    func cancelPlaylistBatch() { pendingPlaylistBatch = nil }

    func addVisibleBatchToPlaylist(_ playlist: SubsonicPlaylist) async {
        guard !isLoading, let batch = pendingPlaylistBatch else { return }
        pendingPlaylistBatch = nil
        isLoading = true
        defer { isLoading = false }
        var attempted = false
        do {
            try requireSameConnection()
            guard playlists.contains(where: { $0.id == playlist.id }),
                  let parameters = SubsonicPlaylistBatch.parameters(playlistID: playlist.id, ids: batch.ids) else {
                throw ServerError.message("Playlist hoặc danh sách bài không hợp lệ; chưa gửi yêu cầu.")
            }
            let server = try validatedServer()
            let user = username.trimmingCharacters(in: .whitespacesAndNewlines)
            let url = try requestURL(server: server, user: user, password: password, endpoint: "updatePlaylist", parameters: parameters)
            guard url.absoluteString.utf8.count <= SubsonicPlaylistBatch.maximumURLBytes else {
                throw ServerError.message("Yêu cầu quá dài; chưa gửi. Hãy chọn danh sách ngắn hơn.")
            }
            attempted = true
            _ = try await requestResponse(endpoint: "updatePlaylist", parameters: parameters)
            // Danh sách mở có thể đã lỗi thời nếu chính playlist này bị thay đổi.
            if activePlaylist?.id == playlist.id {
                activePlaylist = nil
                activePlaylistEntries = []
                resultTitle = "Danh sách trước khi cập nhật playlist"
            }
            notice = "Máy chủ xác nhận yêu cầu thêm \(batch.ids.count) mục; ID không hợp lệ \(batch.invalid), vượt 50 mục \(batch.overLimit). Hãy mở lại playlist để kiểm tra."
        } catch {
            if attempted {
                self.error = "Không xác nhận được kết quả. Máy chủ có thể đã nhận một phần hoặc toàn bộ yêu cầu; hãy kiểm tra playlist trước khi thử lại để tránh thêm trùng."
            } else { self.error = (error as? ServerError)?.description ?? "Không thể chuẩn bị yêu cầu; chưa gửi." }
        }
    }

    func addSongToPlaylist(_ song: SubsonicSong, playlist: SubsonicPlaylist) async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            try requireSameConnection()
            _ = try await requestResponse(endpoint: "updatePlaylist", parameters: [
                URLQueryItem(name: "playlistId", value: playlist.id),
                URLQueryItem(name: "songIdToAdd", value: song.id)
            ])
            notice = "Đã gửi yêu cầu thêm bài vào playlist máy chủ."
        } catch {
            self.error = (error as? ServerError)?.description ?? "Không thể thêm bài vào playlist máy chủ."
        }
    }

    func setStarred(_ song: SubsonicSong, starred: Bool, library: LocalLibrary) async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            try requireSameConnection()
            let pairs = try tracks()
            let index = results.firstIndex(where: { $0.id == song.id })
            let key = index.flatMap { pairs.indices.contains($0) ? pairs[$0].0.serverFavoriteKey : nil }
            _ = try await requestResponse(endpoint: starred ? "star" : "unstar",
                                          parameters: [URLQueryItem(name: "id", value: song.id)])
            if let key = key { library.setServerFavorite(key, value: starred) }
            notice = starred ? "Đã yêu thích trên máy chủ." : "Đã bỏ yêu thích trên máy chủ."
        } catch {
            self.error = (error as? ServerError)?.description ?? "Không thể cập nhật yêu thích trên máy chủ."
        }
    }

    func setRating(_ song: SubsonicSong, value: Int) async {
        guard !isLoading, RatingRules.validRequest(value) else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            try requireSameConnection()
            guard results.contains(where: { $0.id == song.id }) else {
                throw ServerError.message("Bài không còn trong danh sách. Hãy tải lại.")
            }
            _ = try await requestResponse(endpoint: "setRating", parameters: [
                URLQueryItem(name: "id", value: song.id), URLQueryItem(name: "rating", value: String(value))
            ])
            for index in results.indices where results[index].id == song.id { results[index].userRating = RatingRules.displayed(value) }
            for index in activePlaylistEntries.indices where activePlaylistEntries[index].id == song.id { activePlaylistEntries[index].userRating = RatingRules.displayed(value) }
            notice = value == 0 ? "Đã xóa đánh giá trên máy chủ." : "Đã đánh giá \(value) sao trên máy chủ."
        } catch {
            self.error = (error as? ServerError)?.description ?? "Không thể cập nhật đánh giá. Hãy tải lại trạng thái trước khi thử lại."
        }
    }

    func download(_ song: SubsonicSong, into library: LocalLibrary) async {
        guard !isLoading, !library.isBulkDownloading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let pairs = try tracks()
            guard let index = results.firstIndex(where: { $0.id == song.id }), pairs.indices.contains(index) else {
                throw ServerError.message("Bài hát không còn trong danh sách.")
            }
            let info = OfflineTrackInfo(title: song.title, artist: song.artist, album: song.album, sourceKey: pairs[index].0.serverFavoriteKey, genre: song.genre)
            try await library.downloadRemoteTrack(pairs[index].0, info: info, original: originalDownloads)
            notice = "Đã tải bản sao vào thư viện trên máy."
        } catch LocalLibrary.OfflineDownloadError.alreadyDownloaded {
            notice = "Bài này đã có bản tải trong thư viện."
        } catch LocalLibrary.OfflineDownloadError.busy {
            self.error = "Đang nhập hoặc tải nhạc khác; hãy thử lại sau."
        } catch LocalLibrary.OfflineDownloadError.wifiRequired {
            self.error = "Cần Wi-Fi không bị báo tốn dữ liệu để tải. Hãy kiểm tra kết nối hoặc thay đổi tùy chọn tải."
        } catch LocalLibrary.OfflineDownloadError.quotaExceeded {
            self.error = "Bản tải không vừa giới hạn dung lượng đã chọn. Xóa bớt bản tải hoặc đổi giới hạn."
        } catch LocalLibrary.OfflineDownloadError.quotaUnavailable {
            self.error = "Không tính được dung lượng mọi bản tải được nhận diện; chưa tải."
        } catch LocalLibrary.OfflineDownloadError.storageChanged {
            self.error = "Danh sách bản tải thay đổi trong khi kiểm tra; chưa lưu. Hãy thử lại."
        } catch BoundedDownload.Failure.cancelled {
            notice = "Đã hủy tải."
        } catch BoundedDownload.Failure.tooLarge {
            self.error = "Tệp vượt quá giới hạn 500 MB hoặc trống."
        } catch LocalLibrary.OfflineDownloadError.unsupportedType {
            self.error = "Định dạng phản hồi không được hỗ trợ. Kiểm tra tệp hoặc quyền tải trên máy chủ."
        } catch {
            // URL từ lỗi kết nối có thể chứa token; không hiện lỗi URLSession gốc.
            self.error = (error as? ServerError)?.description ?? "Không tải được bài. Kiểm tra kết nối, dung lượng và định dạng máy chủ."
        }
    }

    func cancelDownloads(library: LocalLibrary) {
        bulkCancelRequested = true
        library.cancelOfflineDownload()
    }

    func downloadBatch(into library: LocalLibrary) async {
        guard !isLoading else { return }
        guard library.beginBulkDownload() else { error = "Đang nhập hoặc tải nhạc khác; hãy thử lại sau."; return }
        isLoading = true
        bulkDownloadActive = true
        bulkCancelRequested = false
        bulkCompleted = 0
        var failed = 0
        var skipped = 0
        var networkStopped = false
        var quotaStopped = false
        defer { isLoading = false; bulkDownloadActive = false; library.endBulkDownload() }
        do {
            let pairs = try tracks()
            let songs = results
            let indices = BulkDownloadRules.uniqueIndices(songs.map(\.id), limit: 100)
            bulkTotal = indices.count
            for index in indices {
                guard !bulkCancelRequested else { break }
                guard pairs.indices.contains(index) else { failed += 1; continue }
                let track = pairs[index].0
                let song = songs[index]
                let info = OfflineTrackInfo(title: song.title, artist: song.artist, album: song.album, sourceKey: track.serverFavoriteKey, genre: song.genre)
                if library.hasOfflineCopy(sourceKey: info.sourceKey) { skipped += 1; continue }
                do {
                    try await library.downloadRemoteTrack(track, info: info, original: originalDownloads)
                    bulkCompleted += 1
                } catch LocalLibrary.OfflineDownloadError.wifiRequired {
                    networkStopped = true
                    break
                } catch LocalLibrary.OfflineDownloadError.quotaExceeded {
                    quotaStopped = true
                    break
                } catch LocalLibrary.OfflineDownloadError.quotaUnavailable {
                    quotaStopped = true
                    break
                } catch LocalLibrary.OfflineDownloadError.storageChanged {
                    quotaStopped = true
                    break
                } catch BoundedDownload.Failure.cancelled {
                    bulkCancelRequested = true
                    break
                } catch LocalLibrary.OfflineDownloadError.alreadyDownloaded {
                    skipped += 1
                } catch {
                    failed += 1
                }
            }
            let end = networkStopped ? "Đã dừng vì cần Wi-Fi không bị báo tốn dữ liệu. " : (quotaStopped ? "Đã dừng do giới hạn dung lượng hoặc không kiểm tra được bản tải. " : (bulkCancelRequested ? "Đã hủy. " : "Đã xử lý. "))
            notice = end + "Tải \(bulkCompleted), đã có \(skipped), lỗi \(failed)."
        } catch {
            self.error = (error as? ServerError)?.description ?? "Không thể bắt đầu tải danh sách."
        }
    }

    private func publishMetadata(_ pairs: [(Track, TrackMetadata)], into library: LocalLibrary, only ids: Set<String>? = nil) {
        var metadata = library.metadata
        var favorites: [(String, Bool)] = []
        for (index, pair) in pairs.enumerated() {
            guard ids == nil || ids?.contains(pair.0.id) == true else { continue }
            metadata[pair.0.id] = pair.1
            if let key = pair.0.serverFavoriteKey, results.indices.contains(index) {
                favorites.append((key, results[index].starred != nil || resultTitle == "Bài hát yêu thích"))
            }
        }
        library.metadata = metadata
        library.setServerFavorites(favorites)
    }

    func playResult(at index: Int, into library: LocalLibrary) -> Bool {
        do {
            let pairs = try tracks()
            guard pairs.indices.contains(index) else { throw ServerError.message("Bài không còn trong danh sách.") }
            publishMetadata(pairs, into: library)
            if results.indices.contains(index) { rememberSearchSong(results[index]) }
            library.play(pairs[index].0, in: pairs.map { $0.0 })
            return true
        } catch {
            self.error = (error as? ServerError)?.description ?? "Không thể tạo luồng phát."
            return false
        }
    }

    func playVisible(into library: LocalLibrary, shuffled: Bool) -> Bool {
        do {
            let pairs = try tracks()
            guard !pairs.isEmpty else { throw ServerError.message("Danh sách không có bài.") }
            publishMetadata(pairs, into: library)
            library.playCollection(pairs.map { $0.0 }, shuffled: shuffled)
            return true
        } catch {
            self.error = (error as? ServerError)?.description ?? "Không thể tạo luồng phát."
            return false
        }
    }

    func enqueueVisible(into library: LocalLibrary, playNext: Bool) {
        do {
            let pairs = try tracks()
            guard let plan = library.enqueueServerCollection(pairs.map { $0.0 }, playNext: playNext) else {
                throw ServerError.message("Cần có bài đang phát trong hàng đợi.")
            }
            publishMetadata(pairs, into: library, only: Set(plan.accepted))
            notice = "Đã thêm hoặc chuyển \(plan.accepted.count) bài; bỏ qua \(plan.skipped), vượt giới hạn \(plan.overLimit). Chỉ xử lý các bài đang hiện, tối đa 1.000 bài/lần; mục xung đột định danh cục bộ bị bỏ qua."
        } catch { self.error = (error as? ServerError)?.description ?? "Không thể thêm danh sách vào hàng đợi." }
    }

    func enqueueResult(at index: Int, into library: LocalLibrary, playNext: Bool) {
        do {
            let pairs = try tracks()
            guard pairs.indices.contains(index), results.indices.contains(index), let current = library.current,
                  library.queue.contains(where: { $0.id == current.id }) else {
                throw ServerError.message("Hãy chọn một bài đang phát và tải lại danh sách máy chủ.")
            }
            let (track, info) = pairs[index]
            guard track.id != current.id else { notice = "Bài này đang phát."; return }
            guard library.enqueue(track, playNext: playNext) else {
                let reason = library.errorMessage ?? "Không thể thêm bài vào hàng đợi."
                library.errorMessage = nil
                throw ServerError.message(reason)
            }
            library.metadata[track.id] = info
            if let key = track.serverFavoriteKey {
                library.setServerFavorite(key, value: results[index].starred != nil || resultTitle == "Bài hát yêu thích")
            }
            notice = playNext ? "Đã ưu tiên phát tiếp theo." : "Đã thêm hoặc chuyển bài xuống cuối hàng đợi."
        } catch {
            self.error = (error as? ServerError)?.description ?? "Không thể thêm bài vào hàng đợi."
        }
    }

    func tracks() throws -> [(Track, TrackMetadata)] { try makeServerTracks(results) }

    private func makeServerTracks(_ songs: [SubsonicSong]) throws -> [(Track, TrackMetadata)] {
        try requireSameConnection()
        guard songs.count <= 10_000 else { throw ServerError.message("Danh sách quá lớn để tạo hàng đợi (tối đa 10.000 bài).") }
        guard let server = lastSuccessfulServer, let user = lastSuccessfulUser, let secret = lastSuccessfulPassword else { return [] }
        let occurrences = LibraryRules.occurrenceIndices(songs.map(\.id))
        return try songs.enumerated().map { index, song in
            var streamParameters = [URLQueryItem(name: "id", value: song.id)]
            if maxBitrate > 0 { streamParameters.append(URLQueryItem(name: "maxBitRate", value: String(maxBitrate))) }
            let url = try requestURL(server: server, user: user, password: secret, endpoint: "stream",
                                     parameters: streamParameters)
            // Hash định danh để không đưa địa chỉ máy chủ/tên tài khoản dạng rõ vào UserDefaults.
            let suffix = occurrences[index] == 0 ? "" : "\noccurrence:" + String(occurrences[index])
            let sharedIdentity = server.absoluteString + "\n" + user + "\n" + song.id
            let identityBytes = SHA256.hash(data: Data((sharedIdentity + suffix).utf8))
            let identity = identityBytes.map { String(format: "%02x", $0) }.joined()
            let favoriteBytes = SHA256.hash(data: Data(sharedIdentity.utf8))
            let favoriteKey = "subsonic:" + favoriteBytes.map { String(format: "%02x", $0) }.joined()
            let starURL = try requestURL(server: server, user: user, password: secret, endpoint: "star",
                                         parameters: [URLQueryItem(name: "id", value: song.id)])
            let unstarURL = try requestURL(server: server, user: user, password: secret, endpoint: "unstar",
                                           parameters: [URLQueryItem(name: "id", value: song.id)])
            let artworkURL = try song.coverArt.map { coverID in
                try requestURL(server: server, user: user, password: secret, endpoint: "getCoverArt",
                               parameters: [URLQueryItem(name: "id", value: coverID), URLQueryItem(name: "size", value: "600")])
            }
            let nowPlayingURL = try requestURL(server: server, user: user, password: secret, endpoint: "scrobble",
                                               parameters: [URLQueryItem(name: "id", value: song.id), URLQueryItem(name: "submission", value: "false")])
            let scrobbleURL = try requestURL(server: server, user: user, password: secret, endpoint: "scrobble",
                                            parameters: [URLQueryItem(name: "id", value: song.id), URLQueryItem(name: "submission", value: "true")])
            let originalURL = try requestURL(server: server, user: user, password: secret, endpoint: "download",
                                             parameters: [URLQueryItem(name: "id", value: song.id)])
            let lyricsURL = try requestURL(server: server, user: user, password: secret, endpoint: "getLyricsBySongId",
                                           parameters: [URLQueryItem(name: "id", value: song.id)])
            let track = Track(url: url, stableID: "subsonic:" + identity, artworkURL: artworkURL,
                              serverFavoriteKey: favoriteKey, starURL: starURL, unstarURL: unstarURL,
                              nowPlayingURL: nowPlayingURL, scrobbleURL: scrobbleURL,
                              originalDownloadURL: originalURL, originalExtension: song.suffix, serverLyricsURL: lyricsURL, serverSongID: song.id)
            let meta = TrackMetadata(title: song.title, artist: song.artist, album: song.album, artwork: nil,
                                     trackNumber: song.technical.track, discNumber: song.technical.disc,
                                     genre: song.genre, replayGain: song.serverReplayGain?.tags ?? ReplayGainTags(),
                                     serverTechnical: song.technical, serverReplayGain: song.serverReplayGain)
            return (track, meta)
        }
    }
    private enum ServerError: Error {
        case message(String)
        var description: String { switch self { case .message(let text): return text } }
    }
}

struct SubsonicSearchView: View {
    @EnvironmentObject private var library: LocalLibrary
    @Environment(\.dismiss) private var dismiss
    @StateObject private var model = SubsonicSearchModel()
    @State private var showCreatePlaylist = false
    @State private var newPlaylistName = ""
    @State private var renameTarget: SubsonicPlaylist?
    @State private var renameText = ""
    @State private var showRename = false
    @State private var deleteTarget: SubsonicPlaylist?
    @State private var songToRemove: SubsonicSong?
    @State private var confirmBatch = false
    @State private var showSaveProfile = false
    @State private var newProfileName = ""
    @State private var profileToDelete: ServerProfile?
    @State private var selectedPodcastEpisode: SubsonicPodcastEpisode?
    @State private var serverResumeDraft: ServerQueueResumeDraft?
    @State private var serverSaveDraft: ServerQueueSaveDraft?
    @State private var bookmarkSaveDraft: ServerBookmarkSaveDraft?
    @State private var bookmarkOpenDraft: ServerBookmarkOpenDraft?
    @State private var bookmarkDeleteDraft: ServerBookmarkDeleteDraft?
    @State private var bookmarkEditDraft: ServerBookmarkDeleteDraft?
    @State private var detailSong: SubsonicSong?
    @State private var clearSearchDraft: SubsonicSearchDisplaySnapshot?
    @State private var clearRecentDraft: [SubsonicRecentItem]?
    private var serverSection0: some View {
                Section("Máy chủ Navidrome / Subsonic") {
                    Text(library.network.label).font(.caption).foregroundStyle(.secondary)
                    TextField("https://nhac.example.com", text: $model.baseURL)
                        .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL).disabled(model.isLoading)
                    TextField("Tên đăng nhập", text: $model.username)
                        .textInputAutocapitalization(.never).autocorrectionDisabled().disabled(model.isLoading)
                    SecureField("Mật khẩu", text: $model.password).disabled(model.isLoading)
                    Text("Mật khẩu mặc định chỉ giữ trong bộ nhớ phiên này. Nếu chọn Lưu, mật khẩu được lưu vào Keychain của thiết bị. Chỉ kết nối tới máy chủ bạn tin cậy.")
                        .font(.caption).foregroundStyle(.secondary)
                    Button(model.isLoading ? "Đang xử lý…" : "Kiểm tra kết nối và khả năng") { Task { await model.checkConnection() } }
                        .disabled(model.isLoading || model.bulkDownloadActive || library.isDownloading)
                    if let report = model.diagnostics {
                        Text("Xác thực ping: thành công · API: \(report.apiVersion ?? "không rõ")")
                        Text("OpenSubsonic: \(report.openSubsonic.map { $0 ? "có khai báo" : "không khai báo" } ?? "không rõ")")
                        if let extensions = report.extensions {
                            if extensions.isEmpty { Text("Máy chủ báo không có extension.") }
                            else {
                                ForEach(extensions.keys.sorted(), id: \.self) { name in
                                    Text("\(name): \(extensions[name, default: []].map(String.init).joined(separator: ", "))")
                                        .font(.caption)
                                }
                            }
                        } else { Text("Không xác định được extension; không có nghĩa là máy chủ không hỗ trợ.").font(.caption) }
                        Text("Kết quả chỉ mang tính tham khảo; quyền tài khoản, phiên bản máy chủ và từng chức năng cần thử riêng.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Button("Lưu đăng nhập mặc định (kiểu cũ)") { model.saveCredentials() }.disabled(model.isLoading)
                    if model.hasSavedCredentials {
                        Button("Xóa đăng nhập mặc định (kiểu cũ)", role: .destructive) { model.forgetCredentials() }.disabled(model.isLoading)
                    }
                }
    }

    private var serverSection1: some View {
                Section("Cấu hình máy chủ đã lưu") {
                    Text("Tối đa 20 cấu hình. Mật khẩu ở Keychain thiết bị; tên, địa chỉ HTTPS và tài khoản lưu trong dữ liệu ứng dụng. Không có trong bản sao lưu JSON.")
                        .font(.caption).foregroundStyle(.secondary)
                    Button("Lưu thông tin đang nhập thành cấu hình mới") { newProfileName = ""; showSaveProfile = true }
                        .disabled(model.isLoading || model.bulkDownloadActive || library.isDownloading || !model.profilesAvailable)
                    ForEach(model.profiles) { profile in
                        HStack {
                            Button { model.selectProfile(profile) } label: {
                                VStack(alignment: .leading) {
                                    Text(profile.name)
                                    Text("\(profile.username) · \(profile.server)").font(.caption).foregroundStyle(.secondary)
                                }
                            }.disabled(model.isLoading || model.bulkDownloadActive || library.isDownloading || !model.profilesAvailable)
                            Spacer()
                            Button(role: .destructive) { profileToDelete = profile } label: { Image(systemName: "trash") }
                                .buttonStyle(.borderless).disabled(model.isLoading || model.bulkDownloadActive || library.isDownloading || !model.profilesAvailable)
                                .accessibilityLabel("Xóa cấu hình \(profile.name)")
                        }
                    }
                    Text("Chọn cấu hình chỉ nạp thông tin đăng nhập, không tự kết nối hoặc dừng bài đang phát. Playlist và hàng đợi máy chủ cũ có thể vẫn đang phát; chỉ dùng máy chủ tin cậy.")
                        .font(.caption).foregroundStyle(.secondary)
                }
    }

    private var serverSection2: some View {
                Section("Phạm vi thư mục máy chủ") {
                    Button("Tải thư mục nhạc") { Task { await model.loadMusicFolders() } }.disabled(model.isLoading)
                    if !model.musicFolders.isEmpty {
                        Picker("Thư mục", selection: Binding(get: { model.selectedMusicFolderID }, set: { model.selectMusicFolder($0) })) {
                            Text("Tất cả thư mục").tag(nil as String?)
                            ForEach(model.musicFolders) { folder in Text(folder.name).tag(Optional(folder.id)) }
                        }.disabled(model.isLoading)
                    }
                    Text("Áp dụng cho tìm kiếm, danh sách album/nghệ sĩ, bài ngẫu nhiên, yêu thích và bài theo thể loại nếu máy chủ hỗ trợ. Danh sách thể loại, playlist, đề xuất và nội dung mở trực tiếp có thể không được lọc theo thư mục.")
                        .font(.caption).foregroundStyle(.secondary)
                }
    }

    private var serverSection3: some View {
                Section("Duyệt cây thư mục máy chủ") {
                    Button("Tải thư mục gốc") { Task { await model.loadDirectoryRoot() } }.disabled(model.isLoading)
                    if model.directoryLoaded {
                        Text(model.directoryPath.isEmpty ? "Thư mục gốc" : model.directoryPath.map(\.name).joined(separator: " / "))
                            .font(.caption).foregroundStyle(.secondary)
                        if !model.directoryPath.isEmpty {
                            Button("Về thư mục trước") { Task { await model.directoryBack() } }.disabled(model.isLoading)
                        }
                        ForEach(model.directoryLinks) { link in
                            Button { Task { await model.openDirectory(link) } } label: { Label(link.name, systemImage: "folder") }
                                .disabled(model.isLoading)
                        }
                    }
                    Text("Hiển thị bài trực tiếp trong thư mục ở danh sách bài bên dưới, không tự quét thư mục con. Tương thích tùy máy chủ.")
                        .font(.caption).foregroundStyle(.secondary)
                }
    }

    private var serverSection4: some View {
                Section("Báo lịch sử phát") {
                    Toggle("Gửi lượt nghe tới máy chủ", isOn: Binding(get: { library.scrobbleEnabled }, set: { library.setScrobbleEnabled($0) }))
                    Text("Mặc định tắt. Khi bật, Onye gửi bài đang phát và lượt nghe đủ điều kiện tới máy chủ; máy chủ có thể chuyển tiếp đến dịch vụ như Last.fm. Không gửi bản tải trên máy. Máy chủ có thể đã tự ghi lượt nghe, dẫn đến trùng.")
                        .font(.caption).foregroundStyle(.secondary)
                }
    }

    @ViewBuilder private var serverSection5: some View {
                Section("Chất lượng luồng") {
                    Toggle("Chỉ tải qua Wi-Fi không tốn dữ liệu", isOn: $library.wifiOnlyDownloads)
                        .disabled(library.isDownloading || library.isBulkDownloading)
                    Text("Áp dụng cho tải về, không chặn phát trực tuyến hoặc các yêu cầu API. Nhận diện kết nối phụ thuộc iOS và có thể thay đổi theo mạng.")
                        .font(.caption).foregroundStyle(.secondary)
                    Picker("Giới hạn tổng bản tải nhận diện", selection: Binding(get: { library.downloadQuotaGiB }, set: { library.setDownloadQuota($0) })) {
                        ForEach(DownloadQuota.choices, id: \.self) { value in
                            Text(value == 0 ? "Không giới hạn" : "\(value) GiB").tag(value)
                        }
                    }.disabled(library.isDownloading || library.isBulkDownloading)
                    Text("Chỉ tính tệp có metadata bản tải trong Onye, không tính nhạc nhập, cache, ảnh, tệp tạm hoặc bản tải mất metadata. Nếu không đọc được kích thước, app từ chối tải khi bật giới hạn. Đây không phải giới hạn dung lượng toàn ứng dụng và không bảo đảm tránh đầy ổ đĩa.")
                        .font(.caption).foregroundStyle(.secondary)
                    Toggle("Tải tệp gốc từ máy chủ", isOn: $model.originalDownloads)
                        .disabled(model.isLoading || library.isDownloading || library.isBulkDownloading)
                    Text("Tệp gốc dùng API download và cần quyền tải; tắt tùy chọn sẽ tải luồng theo bitrate. Mỗi bài tối đa 500 MB. Bản đã tải không tự thay thế khi đổi lựa chọn.")
                        .font(.caption).foregroundStyle(.secondary)
                    Picker("Bitrate tối đa", selection: $model.maxBitrate) {
                        Text("Theo máy chủ / gốc").tag(0)
                        Text("64 kbps").tag(64)
                        Text("128 kbps").tag(128)
                        Text("192 kbps").tag(192)
                        Text("320 kbps").tag(320)
                    }
                    Text("Máy chủ quyết định có chuyển mã hay không. Tùy chọn áp dụng khi chọn bài hoặc tải mới; bản tải có thể không phải chất lượng gốc.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if library.isDownloading || model.bulkDownloadActive {
                    Section("Đang tải nhạc") {
                        if model.bulkDownloadActive { Text("Đã tải \(model.bulkCompleted)/\(model.bulkTotal) bài trong lô") }
                        if let progress = library.downloadProgress { ProgressView(value: progress) }
                        else { ProgressView("Đang tải…") }
                        Button("Hủy tải", role: .destructive) { model.cancelDownloads(library: library) }
                    }
                }
    }

    private var serverSection6: some View {
                Section("Tìm bài hát, album, nghệ sĩ") {
                    TextField("Tên bài, album hoặc nghệ sĩ", text: $model.query).disabled(model.isLoading)
                    Button { Task { await model.search() } } label: {
                        if model.isLoading { ProgressView() } else { Text("Tìm kiếm") }
                    }.disabled(model.isLoading)
                    if let snapshot = model.searchDisplaySnapshot {
                        Text("Đã nạp: \(snapshot.songIDs.count) bài · \(snapshot.albumIDs.count) album · \(snapshot.artistIDs.count) nghệ sĩ. Đây không phải tổng trên máy chủ.")
                            .font(.caption).foregroundStyle(.secondary)
                        Text("Mỗi loại xử lý tối đa 10.000 mục server trả về; danh sách có thể thay đổi trong lúc phân trang.")
                            .font(.caption).foregroundStyle(.secondary)
                        Button("Xóa kết quả và từ khóa đang hiện", role: .destructive) { clearSearchDraft = snapshot }.disabled(model.isLoading)
                    }
                }
    }

    private var serverSection7: some View {
                Section("Kết quả máy chủ gần đây · phiên màn hình") {
                    Text("Lưu tối đa 30 mục trong RAM: album/nghệ sĩ từ tìm kiếm và playlist khi mở danh sách máy chủ; với bài hát, dùng menu nhấn giữ để ghi mà không đóng màn hình. Mở lại sẽ tải từ máy chủ, không tự phát. Đóng màn hình, đổi kết nối hoặc thư mục sẽ xóa danh sách. Không chủ ý lưu câu tìm, mật khẩu hay URL; tên và ID do máy chủ trả về có thể tự chứa dữ liệu riêng tư.")
                        .font(.caption).foregroundStyle(.secondary)
                    Button("Xóa mục gần đây", role: .destructive) { clearRecentDraft = model.recentSearchItems }
                        .disabled(model.isLoading || model.recentSearchItems.isEmpty)
                    ForEach(model.recentSearchItems) { item in
                        HStack {
                            Button { Task { await model.openRecentSearchItem(item) } } label: {
                                VStack(alignment: .leading) {
                                    Text(item.title).foregroundStyle(.primary)
                                    Text(item.kindLabel + (item.byline.map { " · " + $0 } ?? "")).font(.caption).foregroundStyle(.secondary)
                                }
                            }.disabled(model.isLoading)
                            Spacer()
                            Button(role: .destructive) { model.removeRecentSearchItem(item) } label: { Image(systemName: "xmark.circle") }
                                .buttonStyle(.borderless).disabled(model.isLoading).accessibilityLabel("Gỡ \(item.title)")
                        }
                    }
                }
    }

    private var serverSection8: some View {
                Section("Khám phá") {
                    Text("Nhấn giữ nghệ sĩ hoặc bài hát để yêu cầu bài tương tự hay bài nổi bật. Máy chủ có thể dùng dịch vụ bên ngoài; kết quả phụ thuộc máy chủ.")
                        .font(.caption).foregroundStyle(.secondary)
                    Button("Lấy tối đa 50 bài ngẫu nhiên") { Task { await model.loadRandomSongs() } }.disabled(model.isLoading)
                    Text("Kết quả do máy chủ chọn và có thể thay đổi khi tải lại.").font(.caption).foregroundStyle(.secondary)
                }
    }

    private var serverSection9: some View {
                Section("Dấu vị trí trên máy chủ") {
                    Text("Chỉ tải/lưu khi bạn yêu cầu. Dấu máy chủ độc lập với dấu trên thiết bị; hỗ trợ bài nhạc, không hỗ trợ podcast/video. Nội dung có thể thay đổi từ thiết bị khác.")
                        .font(.caption).foregroundStyle(.secondary)
                    Button("Tải dấu vị trí máy chủ") { Task { await model.loadServerBookmarks() } }.disabled(model.isLoading)
                    Button("Xem trước lưu vị trí bài đang phát") { bookmarkSaveDraft = model.prepareServerBookmarkSave(library: library) }
                        .disabled(model.isLoading || library.current == nil)
                    if model.serverBookmarksLoaded {
                        Button("Ẩn danh sách dấu") { model.clearServerBookmarks() }
                        Text(model.serverBookmarksSummary).font(.caption).foregroundStyle(.secondary)
                        if model.serverBookmarks.isEmpty { Text("Không có dấu nhạc hỗ trợ.").foregroundStyle(.secondary) }
                        ForEach(model.serverBookmarks) { bookmark in
                            Button {
                                if let draft = model.prepareServerBookmarkOpen(bookmark, library: library) { bookmarkOpenDraft = draft }
                                else { model.error = "Dấu hoặc kết nối đã thay đổi; hãy tải lại." }
                            } label: {
                                VStack(alignment: .leading) {
                                    Text(bookmark.entry?.song?.title ?? "Không rõ tên bài").foregroundStyle(.primary)
                                    Text("\(bookmark.entry?.song?.artist ?? "Không rõ nghệ sĩ") · \(Int(bookmark.seconds)) giây").font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            .contextMenu {
                                Button("Sửa vị trí và ghi chú") {
                                    bookmarkEditDraft = model.prepareServerBookmarkDelete(bookmark)
                                }
                                Button("Xóa dấu trên máy chủ", role: .destructive) {
                                    bookmarkDeleteDraft = model.prepareServerBookmarkDelete(bookmark)
                                }
                            }
                            .disabled(model.isLoading)
                        }
                    }
                }
    }

    private var serverSection10: some View {
                Section("Hàng đợi đã lưu trên máy chủ") {
                    Text("Đọc khi bạn yêu cầu, không ghi lên máy chủ và không thay hàng đợi đang phát. Danh sách kết quả đang xem sẽ được thay thế; video, thư mục và loại không hỗ trợ bị bỏ qua. Chọn bài sẽ phát từ đầu; có thể khôi phục thủ công vị trí nếu máy chủ cung cấp đủ thông tin. Không khôi phục shuffle.")
                        .font(.caption).foregroundStyle(.secondary)
                    Button("Tải hàng đợi máy chủ để xem") { Task { await model.loadSavedServerQueue() } }.disabled(model.isLoading)
                    Button("Xem trước lưu hàng đợi hiện tại lên máy chủ") {
                        serverSaveDraft = model.prepareServerQueueSave(library: library)
                    }.disabled(model.isLoading || library.current == nil)
                    Text("Lưu thủ công sẽ thay thế hàng đợi đã lưu của tài khoản trên máy chủ; không tự đồng bộ. Chỉ hỗ trợ 1–100 bài từ cùng tài khoản, không trộn tệp máy, podcast hoặc máy chủ khác.")
                        .font(.caption).foregroundStyle(.secondary)
                    if model.serverResumeCandidate != nil, model.resultTitle == "Hàng đợi lưu trên máy chủ" {
                        Button("Xem trước khôi phục hàng đợi và vị trí") {
                            if let draft = model.makeServerQueueResumeDraft(library: library) { serverResumeDraft = draft }
                            else { model.error = "Dữ liệu đã đổi hoặc kết nối không còn khớp; hãy tải lại." }
                        }.disabled(model.isLoading)
                    }
                }
    }

    private var serverSection11: some View {
                Section("Đang phát trên máy chủ") {
                    Text("Chỉ tải khi bạn yêu cầu. Máy chủ có thể trả hoạt động của mọi tài khoản, gồm tên người dùng và thiết bị; thông tin có thể cũ hoặc không chính xác. Không tự chia sẻ, lưu hay cập nhật định kỳ.")
                        .font(.caption).foregroundStyle(.secondary)
                    Button("Xem trạng thái đang phát") { Task { await model.loadNowPlaying() } }.disabled(model.isLoading)
                    if model.nowPlayingLoaded {
                        Button("Ẩn và xóa danh sách khỏi màn hình") { model.clearNowPlaying() }
                        if model.nowPlayingTruncated { Text("Chỉ hiện 2.000 mục đầu tiên.").font(.caption).foregroundStyle(.secondary) }
                        if model.nowPlayingEntries.isEmpty { Text("Máy chủ không trả mục nào.").foregroundStyle(.secondary) }
                        ForEach(Array(model.nowPlayingEntries.enumerated()), id: \.offset) { _, entry in
                            VStack(alignment: .leading, spacing: 3) {
                                Text(entry.displayTitle)
                                Text("\(entry.displayArtist) · \(entry.displayUser)").font(.caption).foregroundStyle(.secondary)
                                Text("\(entry.displayPlayer) · \(entry.displayState) · \(entry.displayAge)").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
    }

    private var serverSection12: some View {
                Section("Yêu thích") {
                    Button { Task { await model.loadStarred() } } label: {
                        if model.isLoading { ProgressView() } else { Label("Tải bài hát, album và nghệ sĩ yêu thích", systemImage: "heart") }
                    }.disabled(model.isLoading)
                }
    }

    private var serverSection13: some View {
                Section("Thể loại") {
                    Button("Tải thể loại") { Task { await model.loadGenres() } }.disabled(model.isLoading)
                    ForEach(model.genres) { genre in
                        Button { Task { await model.openGenre(genre) } } label: {
                            HStack {
                                Text(genre.value).foregroundStyle(.primary)
                                Spacer()
                                if let count = genre.songCount { Text("\(count) bài").font(.caption).foregroundStyle(.secondary) }
                            }
                        }
                        .contextMenu {
                            Button { Task { await model.loadAlbumsByGenre(genre) } } label: {
                                Label("Duyệt album thể loại này", systemImage: "square.stack")
                            }
                        }
                        .disabled(model.isLoading)
                    }
                }
    }

    private var serverSection14: some View {
                Section(model.showingSearchArtists ? "Nghệ sĩ · kết quả tìm kiếm" : "Nghệ sĩ") {
                    Button { Task { await model.loadArtists() } } label: {
                        if model.isLoading { ProgressView() } else { Text("Tải nghệ sĩ") }
                    }.disabled(model.isLoading)
                    ForEach(model.artists) { artist in
                        Button { Task { await model.openArtist(artist) } } label: {
                            HStack {
                                Text(artist.name).foregroundStyle(.primary)
                                if artist.starred != nil { Image(systemName: "heart.fill").foregroundStyle(.pink).accessibilityLabel("Đã yêu thích") }
                                Spacer()
                                if let count = artist.albumCount { Text("\(count) album").font(.caption).foregroundStyle(.secondary) }
                            }
                        }
                        .contextMenu {
                            Button("Thông tin nghệ sĩ") { Task { await model.loadArtistInfo(artist) } }
                            Button("Bài của nghệ sĩ tương tự") {
                                Task { await model.loadRecommendations(.similar(artistID: artist.id), title: "Tương tự · " + artist.name) }
                            }
                            Button("Bài nổi bật của nghệ sĩ") {
                                Task { await model.loadRecommendations(.top(artistName: artist.name), title: "Bài nổi bật · " + artist.name) }
                            }
                            Button("Yêu thích nghệ sĩ trên máy chủ") { Task { await model.setCollectionStarred(.artist(artist.id), starred: true) } }
                            Button("Bỏ yêu thích nghệ sĩ trên máy chủ") { Task { await model.setCollectionStarred(.artist(artist.id), starred: false) } }
                        }
                        .disabled(model.isLoading)
                    }
                    if model.hasMoreSearchArtists {
                        Button("Tải thêm nghệ sĩ tìm kiếm") { Task { await model.loadMoreSearchArtists() } }.disabled(model.isLoading)
                    }
                }
    }

    private var serverSection15: some View {
                Section(model.albumSectionTitle) {
                    Picker("Danh sách album", selection: $model.albumOrder) {
                        ForEach(SubsonicAlbumOrder.allCases) { order in Text(order.label).tag(order) }
                    }.disabled(model.isLoading)
                    Button { Task { await model.loadAlbums() } } label: {
                        if model.isLoading { ProgressView() } else { Text("Tải danh sách album") }
                    }.disabled(model.isLoading)
                    HStack {
                        TextField("Từ năm", text: $model.albumYearFrom).keyboardType(.numberPad)
                        TextField("Đến năm", text: $model.albumYearTo).keyboardType(.numberPad)
                    }.disabled(model.isLoading)
                    Button("Tải album theo khoảng năm") { Task { await model.loadAlbumsByYear() } }.disabled(model.isLoading)
                    Text("Có thể nhập năm đầu lớn hơn năm cuối để yêu cầu thứ tự ngược. Nhấn giữ thể loại để duyệt album theo thể loại.")
                        .font(.caption).foregroundStyle(.secondary)
                    Text("Lựa chọn mới áp dụng sau khi nhấn tải; danh sách có thể phụ thuộc khả năng và lịch sử của máy chủ.")
                        .font(.caption).foregroundStyle(.secondary)
                    ForEach(model.albums) { album in
                        Button { Task { await model.openAlbum(album) } } label: {
                            VStack(alignment: .leading) {
                                HStack {
                                    Text(album.name).foregroundStyle(.primary)
                                    if album.starred != nil { Image(systemName: "heart.fill").foregroundStyle(.pink).accessibilityLabel("Đã yêu thích") }
                                }
                                Text(album.artist ?? "Nghệ sĩ không rõ").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .contextMenu {
                            Button("Thông tin album") { Task { await model.loadAlbumInfo(album) } }
                            Button("Yêu thích album trên máy chủ") { Task { await model.setCollectionStarred(.album(album.id), starred: true) } }
                            Button("Bỏ yêu thích album trên máy chủ") { Task { await model.setCollectionStarred(.album(album.id), starred: false) } }
                        }
                        .disabled(model.isLoading)
                    }
                    if model.hasMoreSearchAlbums {
                        Button("Tải thêm album tìm kiếm") { Task { await model.loadMoreSearchAlbums() } }.disabled(model.isLoading)
                    }
                    if model.hasMoreAlbums {
                        Button("Tải thêm album") { Task { await model.loadMoreAlbums() } }.disabled(model.isLoading)
                    }
                }
    }

    private var serverSection16: some View {
                Section("Podcast máy chủ") {
                    Button("Tải các kênh podcast") { Task { await model.loadPodcastChannels() } }.disabled(model.isLoading)
                    ForEach(model.podcastChannels) { channel in
                        Button(channel.displayName) { Task { await model.openPodcast(channel) } }.disabled(model.isLoading)
                    }
                    if let channel = model.activePodcast {
                        Text("Tập · \(channel.displayName)").font(.headline)
                        if model.podcastEpisodes.isEmpty { Text("Không có tập được trả về.").foregroundStyle(.secondary) }
                        ForEach(Array(model.podcastEpisodes.enumerated()), id: \.offset) { _, episode in
                            Button {
                                selectedPodcastEpisode = episode
                            } label: {
                                VStack(alignment: .leading) {
                                    Text(episode.displayName)
                                    Text(episode.playable(channel: channel.id) ? "Sẵn sàng phát" : "Không có luồng hoàn tất")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }.disabled(model.isLoading || !episode.playable(channel: channel.id))
                        }
                    }
                    Text("Chỉ phát tập hoàn tất có streamId qua máy chủ HTTPS; mở một tập thay hàng đợi. Không tự truy cập RSS hay URL ảnh ngoài, không tải offline hoặc sửa đăng ký podcast.")
                        .font(.caption).foregroundStyle(.secondary)
                }
    }

    private var serverSection17: some View {
                Section("Playlist máy chủ") {
                    Button("Tạo playlist mới") { showCreatePlaylist = true }.disabled(model.isLoading)
                    Button { Task { await model.loadPlaylists() } } label: {
                        if model.isLoading { ProgressView() } else { Text("Tải playlist") }
                    }.disabled(model.isLoading)
                    ForEach(model.playlists) { playlist in
                        Button { Task { await model.openPlaylist(playlist) } } label: {
                            VStack(alignment: .leading) {
                                Text(playlist.name).foregroundStyle(.primary)
                                Text("\(playlist.songCount ?? 0) bài").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .contextMenu {
                            Button {
                                renameTarget = playlist
                                renameText = playlist.name
                                showRename = true
                            } label: { Label("Đổi tên playlist", systemImage: "pencil") }
                            Button(role: .destructive) { deleteTarget = playlist } label: {
                                Label("Xóa playlist", systemImage: "trash")
                            }
                        }
                        .disabled(model.isLoading)
                    }
                }
    }

    private var serverSection18: some View {
                Section(model.resultTitle) {
                    if !model.results.isEmpty {
                        HStack {
                            Button("Phát danh sách") { if model.playVisible(into: library, shuffled: false) { dismiss() } }
                            Button("Phát ngẫu nhiên") { if model.playVisible(into: library, shuffled: true) { dismiss() } }
                        }.disabled(model.isLoading)
                        Menu("Thêm danh sách vào hàng đợi") {
                            Button("Phát tiếp theo") { model.enqueueVisible(into: library, playNext: true) }
                            Button("Thêm xuống cuối") { model.enqueueVisible(into: library, playNext: false) }
                        }.disabled(model.isLoading || library.current == nil)
                        Text("Chỉ áp dụng cho các bài đã nạp trong danh sách đang hiện; không tự nạp thêm trang. Hàng đợi nhóm tối đa 1.000 bài/lần.")
                            .font(.caption).foregroundStyle(.secondary)
                        Button("Thêm tối đa 50 mục đang hiện vào playlist máy chủ") {
                            Task { await model.choosePlaylistForVisibleBatch() }
                        }.disabled(model.isLoading)
                        Text("Giữ các lần xuất hiện trùng; không tự nạp thêm trang. Máy chủ quyết định quyền sửa và có thể xử lý mục trùng khác nhau.")
                            .font(.caption).foregroundStyle(.secondary)
                        Button("Tải tối đa 100 bài về máy") { confirmBatch = true }.disabled(model.isLoading || library.isDownloading)
                    }
                    if model.results.isEmpty { Text("Chưa có kết quả.").foregroundStyle(.secondary) }
                    ForEach(Array(model.results.indices), id: \.self) { index in
                        let song = model.results[index]
                        Button {
                            if model.playResult(at: index, into: library) { dismiss() }
                        } label: {
                            VStack(alignment: .leading) {
                                Text(song.title).foregroundStyle(.primary)
                                Text(song.artist ?? "Nghệ sĩ không rõ").font(.caption).foregroundStyle(.secondary)
                                if let rating = song.userRating {
                                    Label("\(rating)/5", systemImage: "star.fill").font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                        .contextMenu {
                            if model.showingSearchArtists {
                                Button("Ghi vào gần đây trong phiên này") { model.rememberSearchSong(song) }
                            }
                            Button("Thông tin tệp máy chủ") { detailSong = song }
                            if let artistID = song.artistId, !artistID.isEmpty {
                                Button("Bài của nghệ sĩ tương tự") {
                                    Task { await model.loadRecommendations(.similar(artistID: artistID), title: "Tương tự · " + (song.artist ?? song.title)) }
                                }
                            }
                            if let artist = song.artist, !artist.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                Button("Bài nổi bật của nghệ sĩ") {
                                    Task { await model.loadRecommendations(.top(artistName: artist), title: "Bài nổi bật · " + artist) }
                                }
                            }
                            Menu("Đánh giá trên máy chủ") {
                                ForEach(1...5, id: \.self) { rating in
                                    Button("\(rating) sao") { Task { await model.setRating(song, value: rating) } }
                                }
                                Button("Xóa đánh giá") { Task { await model.setRating(song, value: 0) } }
                            }
                            Button { model.enqueueResult(at: index, into: library, playNext: true) } label: {
                                Label("Phát tiếp theo", systemImage: "text.line.first.and.arrowtriangle.forward")
                            }.disabled(library.current == nil)
                            Button { model.enqueueResult(at: index, into: library, playNext: false) } label: {
                                Label("Thêm vào cuối hàng đợi", systemImage: "text.badge.plus")
                            }.disabled(library.current == nil)
                            if model.activePlaylist != nil {
                                Button(role: .destructive) { songToRemove = song } label: {
                                    Label("Gỡ khỏi playlist này", systemImage: "trash")
                                }
                            }
                            Button { Task { await model.choosePlaylist(for: song) } } label: {
                                Label("Thêm vào playlist máy chủ", systemImage: "text.badge.plus")
                            }
                            Button { Task { await model.download(song, into: library) } } label: {
                                Label("Tải bản sao về máy", systemImage: "arrow.down.circle")
                            }
                            Button { Task { await model.setStarred(song, starred: true, library: library) } } label: {
                                Label("Yêu thích trên máy chủ", systemImage: "heart")
                            }
                            Button { Task { await model.setStarred(song, starred: false, library: library) } } label: {
                                Label("Bỏ yêu thích trên máy chủ", systemImage: "heart.slash")
                            }
                        }
                        .disabled(model.isLoading)
                    }
                    if model.hasMoreSongs {
                        Button("Tải thêm bài hát") { Task { await model.loadMoreSongs() } }.disabled(model.isLoading)
                    }
                    if model.hasMoreGenreSongs {
                        Button("Tải thêm bài theo thể loại") { Task { await model.loadMoreGenreSongs() } }.disabled(model.isLoading)
                    }
                }
    }

    var body: some View { NavigationStack { serverFinalContent } }

    private var serverForm: some View {
            Form {
                Group {
                    serverSection0
                    serverSection1
                    serverSection2
                    serverSection3
                    serverSection4
                    serverSection5
                    serverSection6
                }
                Group {
                    serverSection7
                    serverSection8
                    serverSection9
                    serverSection10
                    serverSection11
                    serverSection12
                    serverSection13
                }
                Group {
                    serverSection14
                    serverSection15
                    serverSection16
                    serverSection17
                    serverSection18
                }
            }
            .navigationTitle("Nguồn nhạc")
    }

    private var serverDialogs1: some View {
        serverForm
            .confirmationDialog("Xóa mục máy chủ gần đây?", isPresented: Binding(get: { clearRecentDraft != nil }, set: { if !$0 { clearRecentDraft = nil } }), titleVisibility: .visible) {
                if let expected = clearRecentDraft {
                    Button("Xóa danh sách", role: .destructive) {
                        if !model.clearRecentSearchItems(expected: expected) { model.error = "Danh sách đã thay đổi; chưa xóa." }
                        clearRecentDraft = nil
                    }
                }
                Button("Hủy", role: .cancel) { clearRecentDraft = nil }
            } message: { Text("Chỉ xóa danh sách tạm trong màn hình, không xóa dữ liệu máy chủ hoặc hàng đợi.") }
            .confirmationDialog("Xóa kết quả tìm kiếm đang hiện?", isPresented: Binding(get: { clearSearchDraft != nil }, set: { if !$0 { clearSearchDraft = nil } }), titleVisibility: .visible) {
                if let snapshot = clearSearchDraft {
                    Button("Xóa kết quả và từ khóa", role: .destructive) {
                        if !model.clearDisplayedSearch(expected: snapshot) { model.error = "Kết quả hoặc từ khóa đã thay đổi; chưa xóa." }
                        clearSearchDraft = nil
                    }
                }
                Button("Hủy", role: .cancel) { clearSearchDraft = nil }
            } message: { Text("Chỉ xóa kết quả và từ khóa trong màn hình này, không xóa hàng đợi, dữ liệu máy chủ hay thông tin đăng nhập.") }
            .confirmationDialog("Tải nhạc về thiết bị?", isPresented: $confirmBatch, titleVisibility: .visible) {
                Button("Tải tối đa 100 bài") { Task { await model.downloadBatch(into: library) } }
                Button("Hủy", role: .cancel) { }
            } message: { Text("Chỉ tải các bài trong danh sách đang hiện, tối đa 100 bài khác nhau và 500 MB mỗi bài. Có thể dùng nhiều dữ liệu di động và dung lượng; chất lượng do máy chủ quyết định.") }
            .confirmationDialog("Xóa playlist trên máy chủ?", isPresented: Binding(get: { deleteTarget != nil }, set: { if !$0 { deleteTarget = nil } }), titleVisibility: .visible) {
                if let playlist = deleteTarget {
                    Button("Xóa playlist", role: .destructive) {
                        deleteTarget = nil
                        Task { await model.deletePlaylist(playlist) }
                    }
                }
                Button("Hủy", role: .cancel) { deleteTarget = nil }
            } message: { Text("Xóa ‘\(deleteTarget?.name ?? "")’ trên máy chủ, không xóa các tệp nhạc. Máy chủ quyết định quyền xóa.") }
            .alert("Đổi tên playlist máy chủ", isPresented: $showRename) {
                TextField("Tên playlist", text: $renameText)
                Button("Lưu") {
                    if let playlist = renameTarget {
                        let name = renameText
                        Task { await model.renamePlaylist(playlist, to: name) }
                    }
                    renameTarget = nil
                }
                Button("Hủy", role: .cancel) { renameTarget = nil }
            } message: { Text("Thay đổi được gửi đến máy chủ và phụ thuộc quyền tài khoản.") }
            .confirmationDialog("Gỡ bài khỏi playlist máy chủ?", isPresented: Binding(get: { songToRemove != nil }, set: { if !$0 { songToRemove = nil } }), titleVisibility: .visible) {
                if let song = songToRemove {
                    Button("Gỡ một lần xuất hiện", role: .destructive) {
                        songToRemove = nil
                        Task { await model.removeFromActivePlaylist(song) }
                    }
                }
                Button("Hủy", role: .cancel) { songToRemove = nil }
            } message: { Text("Thay đổi được gửi tới máy chủ. Nếu bài xuất hiện nhiều lần, chỉ gỡ lần đầu.") }
            .confirmationDialog("Thêm danh sách vào playlist máy chủ", isPresented: $model.showBatchPlaylistChoices, titleVisibility: .visible) {
                ForEach(model.playlists) { playlist in
                    Button(playlist.name) { Task { await model.addVisibleBatchToPlaylist(playlist) } }
                }
                Button("Hủy", role: .cancel) { model.cancelPlaylistBatch() }
            } message: { Text("Tối đa 50 mục hợp lệ đang hiện, kể cả mục trùng; có thể thêm trùng bài đã có. Kiểm tra playlist trước khi thử lại nếu mạng lỗi.") }
            .confirmationDialog("Chọn playlist máy chủ", isPresented: $model.showPlaylistChoices, titleVisibility: .visible) {
                ForEach(model.playlists) { playlist in
                    Button(playlist.name) {
                        if let song = model.playlistChoiceSong { Task { await model.addSongToPlaylist(song, playlist: playlist) } }
                    }
                }
                Button("Hủy", role: .cancel) { model.playlistChoiceSong = nil }
            }
    }

    private var serverDialogs2: some View {
        serverDialogs1
            .alert("Tạo playlist trên máy chủ", isPresented: $showCreatePlaylist) {
                TextField("Tên playlist", text: $newPlaylistName)
                Button("Tạo") { let name = newPlaylistName; newPlaylistName = ""; Task { await model.createPlaylist(named: name) } }
                Button("Hủy", role: .cancel) { newPlaylistName = "" }
            }
            .alert("Lưu cấu hình mới", isPresented: $showSaveProfile) {
                TextField("Tên cấu hình", text: $newProfileName)
                Button("Lưu") { model.createProfile(name: newProfileName) }
                Button("Hủy", role: .cancel) { }
            } message: { Text("Lưu địa chỉ, tài khoản và mật khẩu đang nhập; không tự kiểm tra kết nối.") }
    }

    private var serverDialogs3: some View {
        serverDialogs2
            .confirmationDialog("Xóa cấu hình?", isPresented: Binding(get: { profileToDelete != nil }, set: { if !$0 { profileToDelete = nil } }), titleVisibility: .visible) {
                if let profile = profileToDelete {
                    Button("Xóa cấu hình và mật khẩu", role: .destructive) { model.deleteProfile(profile); profileToDelete = nil }
                }
                Button("Hủy", role: .cancel) { profileToDelete = nil }
            } message: { Text("Xóa cấu hình và mật khẩu tương ứng khỏi thiết bị; không xóa dữ liệu trên máy chủ và không ngắt bài đang phát.") }
            .confirmationDialog("Lưu dấu vị trí máy chủ?", isPresented: Binding(get: { bookmarkSaveDraft != nil }, set: { if !$0 { bookmarkSaveDraft = nil } }), titleVisibility: .visible) {
                if let draft = bookmarkSaveDraft {
                    Button("Lưu và thay thế dấu cũ", role: .destructive) {
                        bookmarkSaveDraft = nil
                        Task { await model.saveServerBookmark(draft, library: library) }
                    }
                }
                Button("Hủy", role: .cancel) { bookmarkSaveDraft = nil }
            } message: {
                if let draft = bookmarkSaveDraft {
                    Text("Sẽ lưu ‘\(String(draft.title.prefix(200)))’ tại \(Double(draft.position) / 1_000) giây, chụp khi bạn bấm xem trước. Dấu đã có của bài này trên máy chủ, bao gồm ghi chú, có thể bị thay thế; không thể hoàn tác. Không thay dấu cục bộ.")
                }
            }
            .confirmationDialog("Xóa dấu vị trí trên máy chủ?", isPresented: Binding(get: { bookmarkDeleteDraft != nil }, set: { if !$0 { bookmarkDeleteDraft = nil } }), titleVisibility: .visible) {
                if let draft = bookmarkDeleteDraft {
                    Button("Xóa dấu trên máy chủ", role: .destructive) {
                        bookmarkDeleteDraft = nil
                        Task { await model.deleteServerBookmark(draft) }
                    }
                }
                Button("Hủy", role: .cancel) { bookmarkDeleteDraft = nil }
            } message: {
                if let draft = bookmarkDeleteDraft {
                    Text("Xóa dấu của ‘\(String(draft.title.prefix(200)))’ tại \(Double(draft.milliseconds) / 1_000) giây trên máy chủ, không xóa dấu cục bộ hay tệp nhạc. Không có hoàn tác. Onye sẽ tải lại và so sánh dấu trước khi gửi, nhưng thiết bị khác vẫn có thể thay đổi đồng thời.")
                }
            }
            .confirmationDialog("Mở dấu vị trí máy chủ?", isPresented: Binding(get: { bookmarkOpenDraft != nil }, set: { if !$0 { bookmarkOpenDraft = nil } }), titleVisibility: .visible) {
                if let draft = bookmarkOpenDraft {
                    Button("Mở tạm dừng") {
                        if model.openServerBookmark(draft, library: library) { dismiss() }
                        bookmarkOpenDraft = nil
                    }
                }
                Button("Hủy", role: .cancel) { bookmarkOpenDraft = nil }
            } message: { Text("Sẽ thay hàng đợi bằng một bài, tắt shuffle và xóa phiên cục bộ đã lưu. Mở tạm dừng; tua có thể lệch hoặc thất bại. Dữ liệu máy chủ có thể đã thay đổi sau khi tải.") }
            .confirmationDialog("Thay hàng đợi đã lưu trên máy chủ?", isPresented: Binding(get: { serverSaveDraft != nil }, set: { if !$0 { serverSaveDraft = nil } }), titleVisibility: .visible) {
                if let draft = serverSaveDraft {
                    Button("Lưu và thay thế", role: .destructive) {
                        serverSaveDraft = nil
                        Task { await model.saveServerQueue(draft, library: library) }
                    }
                }
                Button("Hủy", role: .cancel) { serverSaveDraft = nil }
            } message: {
                if let draft = serverSaveDraft {
                    Text("Sẽ gửi \(draft.items.count) bài theo thứ tự hiển thị và vị trí thực tế của ‘\(String(draft.title.prefix(200)))’ khi gửi. Hàng đợi đã lưu của tài khoản sẽ bị thay thế, không có hoàn tác; thiết bị khác có thể ghi đè đồng thời. Shuffle và thứ tự ngẫu nhiên không được lưu.")
                }
            }
            .confirmationDialog("Khôi phục hàng đợi máy chủ?", isPresented: Binding(get: { serverResumeDraft != nil }, set: { if !$0 { serverResumeDraft = nil } }), titleVisibility: .visible) {
                if let draft = serverResumeDraft {
                    Button("Mở tạm dừng tại vị trí đã lưu") {
                        if model.resumeSavedServerQueue(draft, into: library) { dismiss() }
                        serverResumeDraft = nil
                    }
                }
                Button("Hủy", role: .cancel) { serverResumeDraft = nil }
            } message: {
                if let draft = serverResumeDraft {
                    Text("Sẽ thay hàng đợi hiện tại bằng \(draft.candidate.songIDs.count) bài được giữ, mở ‘\(String(draft.candidate.title.prefix(200)))’ tại khoảng \(draft.candidate.position) giây và tạm dừng. Shuffle sẽ tắt; phiên cục bộ đã lưu sẽ bị xóa. Tua luồng có thể thất bại hoặc không chính xác. Không ghi hàng đợi lên máy chủ.")
                }
            }
    }

    private var serverFinalContent: some View {
        serverDialogs3
            .confirmationDialog("Mở tập podcast?", isPresented: Binding(get: { selectedPodcastEpisode != nil }, set: { if !$0 { selectedPodcastEpisode = nil } }), titleVisibility: .visible) {
                if let episode = selectedPodcastEpisode {
                    if let id = model.podcastProgressID(episode), let position = library.podcastProgress[id], position > 0 {
                        Button("Mở tại \(Int(position)) giây (tạm dừng)") {
                            if model.playPodcastEpisode(episode, resumeSaved: true, into: library) { dismiss() }
                            selectedPodcastEpisode = nil
                        }
                    }
                    Button("Phát từ đầu") {
                        if model.playPodcastEpisode(episode, resumeSaved: false, into: library) { dismiss() }
                        selectedPodcastEpisode = nil
                    }
                    if let id = model.podcastProgressID(episode), library.podcastProgress[id] != nil {
                        Button("Xóa vị trí đã lưu", role: .destructive) {
                            library.removePodcastProgress(id)
                            selectedPodcastEpisode = nil
                        }
                    }
                }
                Button("Hủy", role: .cancel) { selectedPodcastEpisode = nil }
            } message: { Text("Mở tập sẽ thay hàng đợi. Vị trí được lưu trên thiết bị, có thể lệch hoặc không tua được; xóa vị trí khi đang nghe có thể khiến nó được ghi lại.") }
            .sheet(item: $bookmarkEditDraft) { draft in
                ServerBookmarkEditView(model: model, original: draft)
            }
            .sheet(item: $detailSong) { song in SubsonicSongDetailsView(song: song) }
            .sheet(item: $model.collectionInfo) { info in SubsonicCollectionInfoView(info: info) }
            .onAppear { model.loadSavedCredentials(); model.loadProfiles() }
            .onChange(of: model.baseURL) { _ in model.clearDiagnostics(); model.clearNowPlaying(); model.clearServerResumeCandidate(); model.clearServerBookmarks(); model.clearRecentSearchItems() }
            .onChange(of: model.username) { _ in model.clearDiagnostics(); model.clearNowPlaying(); model.clearServerResumeCandidate(); model.clearServerBookmarks(); model.clearRecentSearchItems() }
            .onChange(of: model.password) { _ in model.clearDiagnostics(); model.clearNowPlaying(); model.clearServerResumeCandidate(); model.clearServerBookmarks(); model.clearRecentSearchItems() }
            .onDisappear {
                model.clearRecentSearchItems()
                model.clearNowPlaying()
                model.clearServerBookmarks()
                if model.bulkDownloadActive || library.isDownloading { model.cancelDownloads(library: library) }
            }
            .onChange(of: model.maxBitrate) { value in UserDefaults.standard.set(value, forKey: "onye.subsonic.maxBitrate") }
            .onChange(of: model.originalDownloads) { value in UserDefaults.standard.set(value, forKey: "onye.subsonic.originalDownloads") }
            .toolbar { Button("Đóng") { dismiss() } }
            .alert("Máy chủ", isPresented: Binding(get: { model.notice != nil }, set: { if !$0 { model.notice = nil } })) {
                Button("Đóng", role: .cancel) { model.notice = nil }
            } message: { Text(model.notice ?? "") }
            .alert("Nguồn nhạc", isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })) {
                Button("Đóng", role: .cancel) { model.error = nil }
            } message: { Text(model.error ?? "") }
    }
}
