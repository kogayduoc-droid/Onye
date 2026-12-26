// Onye iOS is a port of Mochy Music by realidkroo: https://github.com/realidkroo/Mochy-Music
import SwiftUI
import AVFoundation
import MediaPlayer
import ImageIO
import UniformTypeIdentifiers

@main
struct OnyeApp: App {
    var body: some Scene {
        WindowGroup { StorageGateView() }
    }
}

/// Chỉ khởi tạo bộ phát/thư viện sau khi cửa kiểm tra dữ liệu đã cho phép.
struct OnyeLiveRoot: View {
    @StateObject private var library = LocalLibrary()
    @StateObject private var audioLab = AudioLabController()
    @Environment(\.scenePhase) private var scenePhase
    var body: some View {
        OnyeRootTabView()
            .environmentObject(library)
            .environmentObject(audioLab)
            .onAppear { library.audioLabProcessor = audioLab.processor }
            .onOpenURL { url in library.receiveOpenedAudio(url) }
            .onChange(of: scenePhase) { phase in
                if phase == .active { library.enforceSleepDeadline() }
            }
    }
}

struct Track: Identifiable {
    let url: URL
    var stableID: String? = nil
    // URL bìa có thể chứa token, chỉ tồn tại trong hàng đợi ở bộ nhớ.
    var artworkURL: URL? = nil
    var serverFavoriteKey: String? = nil
    var starURL: URL? = nil
    var unstarURL: URL? = nil
    var nowPlayingURL: URL? = nil
    var scrobbleURL: URL? = nil
    var originalDownloadURL: URL? = nil
    var originalExtension: String? = nil
    var fileCreatedAt: Date? = nil
    // URL kèm token chỉ tồn tại trong bộ nhớ, không lưu vào phiên.
    var serverLyricsURL: URL? = nil
    // ID gốc chỉ trong RAM, dùng lưu hàng đợi theo thao tác người dùng.
    var serverSongID: String? = nil
    var id: String { stableID ?? url.lastPathComponent }
    var title: String { url.deletingPathExtension().lastPathComponent }
}

struct TrackMetadata {
    var title: String?
    var artist: String?
    var album: String?
    var artwork: UIImage?
    var albumArtist: String? = nil
    var trackNumber: Int? = nil
    var discNumber: Int? = nil
    var genre: String? = nil
    var replayGain: ReplayGainTags = ReplayGainTags()
    var serverTechnical: SubsonicSongTechnical? = nil
    var serverReplayGain: SubsonicReplayGain? = nil
}

struct OfflineTrackInfo: Codable {
    let title: String
    let artist: String?
    let album: String?
    var sourceKey: String? = nil
    var genre: String? = nil
}

struct PlaybackSnapshot: Codable, Equatable {
    var currentID: String
    var queueIDs: [String]
    var position: Double
    var shuffle: Bool
    var repeatMode: Int
}

struct LocalPlaylist: Identifiable, Codable {
    let id: UUID
    var name: String
    var trackIDs: [String]
    var coverStyle: String? = nil
}

@MainActor
final class LocalLibrary: ObservableObject {
    private(set) var localIndex = LocalTrackIndex([])
    @Published var tracks: [Track] = [] {
        didSet {
            localIndex = LocalTrackIndex(tracks)
            filteredCache.clear(); artistCache.clear(); albumCache.clear(); genreCache.clear()
        }
    }
    @Published private(set) var queueRevision = QueueRevision()
    @Published var queue: [Track] = [] { didSet { queueRevision = queueRevision.next() } }
    @Published var metadata: [String: TrackMetadata] = [:] { didSet { filteredCache.clear(); artistCache.clear(); albumCache.clear(); genreCache.clear() } }
    @Published private(set) var trackOverrides: [String: TrackOverride] = {
        guard let data = UserDefaults.standard.data(forKey: "onye.track.overrides"),
              let values = try? JSONDecoder().decode([String: TrackOverride].self, from: data) else { return [:] }
        return values
    }() { didSet { filteredCache.clear(); artistCache.clear(); albumCache.clear(); genreCache.clear() } }
    @Published private(set) var batchOverrideUndo: BatchOverrideUndo?
    @Published private(set) var playlistRemovalUndo: PlaylistRemovalUndo?
    @Published private(set) var playlistSortUndo: PlaylistRemovalUndo?
    @Published private(set) var playlistAddUndo: PlaylistRemovalUndo?
    @Published private(set) var playlistRelinkUndo: PlaylistRemovalUndo?
    @Published private(set) var playlistCoverRevision = 0
    @Published private(set) var namedSessions: [NamedPlaybackSession] = {
        guard let data = UserDefaults.standard.data(forKey: "onye.named.sessions"), data.count <= NamedPlaybackSessions.maximumDataBytes,
              let values = try? JSONDecoder().decode([NamedPlaybackSession].self, from: data), NamedPlaybackSessions.valid(values) else { return [] }
        return values
    }()
    @Published private(set) var smartCollections: [SavedSmartCollection] = {
        guard let data = UserDefaults.standard.data(forKey: "onye.smart.collections"),
              let values = try? JSONDecoder().decode([SavedSmartCollection].self, from: data),
              SavedSmartCollectionPolicy.valid(values) else { return [] }
        return values
    }()
    @Published var current: Track? { didSet { queueRevision = queueRevision.next() } }
    @Published var isPlaying = false
    @Published var isBuffering = false
    @Published var canRetryPlayback = false
    @Published var network = NetworkSnapshot.checking
    @Published private(set) var jumpSeconds = PlaybackJumpPolicy.interval(UserDefaults.standard.integer(forKey: "onye.jumpSeconds"))
    @Published private(set) var playbackPitchMode = PlaybackPitchMode.fromStored(UserDefaults.standard.string(forKey: "onye.pitchMode"))
    @Published private(set) var playerVolumePercent: Int = {
        let stored = UserDefaults.standard.object(forKey: "onye.player.volumePercent") as? NSNumber
        return PlayerVolumePolicy.percentage(stored?.intValue)
    }()
    private var originalPitchAlgorithm: AVAudioTimePitchAlgorithm?
    @Published var playbackRate: Float = {
        let saved = UserDefaults.standard.float(forKey: "onye.playbackRate")
        return PlaybackSpeed.valid(saved) ? saved : 1
    }()
    @Published var errorMessage: String?
    @Published var isImporting = false
    @Published var importStatus = ""
    @Published var importSummary: String?
    @Published var isDownloading = false
    @Published private(set) var isBulkDownloading = false
    @Published var downloadProgress: Double?
    @Published private(set) var downloadQuotaGiB: Int = {
        let stored = UserDefaults.standard.integer(forKey: "onye.download.quotaGiB")
        return DownloadQuota.valid(stored) ? stored : 0
    }()
    @Published var wifiOnlyDownloads = UserDefaults.standard.bool(forKey: "onye.download.wifiOnly") {
        didSet { UserDefaults.standard.set(wifiOnlyDownloads, forKey: "onye.download.wifiOnly") }
    }
    @Published var position: Double = 0
    @Published var duration: Double = 0
    @Published private(set) var abStart: Double?
    @Published private(set) var abRange: ABRepeatRange?
    private var abSeekID: UUID?
    @Published var shuffle = false { didSet { if oldValue != shuffle { queueRevision = queueRevision.next() } } }
    @Published var repeatMode = 0 // 0: tắt, 1: lặp danh sách, 2: lặp một bài
    @Published private(set) var replayGainMode = ReplayGainMode.stored(UserDefaults.standard.string(forKey: "onye.replayGainMode"))
    @Published private(set) var useServerReplayGain = UserDefaults.standard.bool(forKey: "onye.replayGain.serverOptIn")
    @Published var sleepEnd: Date?
    @Published private(set) var sleepTracksRemaining: Int?
    var sleepAfterTrack: Bool { sleepTracksRemaining == 1 }
    @Published var sleepFadeEnabled = UserDefaults.standard.bool(forKey: "onye.sleep.fade") {
        didSet {
            UserDefaults.standard.set(sleepFadeEnabled, forKey: "onye.sleep.fade")
            refreshSleepFade()
        }
    }
    @Published var favorites: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "onye.favorites") ?? []) { didSet { filteredCache.clear() } }
    @Published private(set) var scrobbleEnabled = UserDefaults.standard.bool(forKey: "onye.subsonic.scrobble")
    @Published var serverFavorites: Set<String> = []
    @Published var updatingServerFavorites: Set<String> = []
    @Published var recentIDs: [String] = UserDefaults.standard.stringArray(forKey: "onye.recent") ?? []
    @Published private(set) var recentSearchTrackIDs: [String] = {
        if case .saved(let ids) = RecentSearchStorage.read(.standard) { return ids }
        return []
    }()
    @Published private(set) var recentSearchStorageState: RecentSearchStorage.State = RecentSearchStorage.read(.standard)
    @Published private(set) var recentSearchGroups: [RecentSearchGroup] = {
        if case .saved(let groups) = RecentSearchGroupStorage.read(.standard) { return groups }
        return []
    }()
    @Published private(set) var recentSearchGroupStorageState: RecentSearchGroupStorage.State = RecentSearchGroupStorage.read(.standard)
    @Published private(set) var localPlayCounts: [String: Int] = {
        guard let data = UserDefaults.standard.data(forKey: "onye.playCounts"),
              let counts = try? JSONDecoder().decode([String: Int].self, from: data), LocalPlayCounts.valid(counts) else { return [:] }
        return counts
    }() { didSet { filteredCache.clear() } }
    @Published private(set) var localLastListens: [String: Double] = {
        guard let data = UserDefaults.standard.data(forKey: "onye.lastListens"),
              let values = try? JSONDecoder().decode([String: Double].self, from: data), LocalLastListens.valid(values) else { return [:] }
        return values
    }() { didSet { filteredCache.clear() } }
    @Published private(set) var localListenEventsState = LocalListenEvents.read(.standard)
    @Published private(set) var bookmarks: [String: Double] = {
        guard let data = UserDefaults.standard.data(forKey: "onye.bookmarks"),
              let values = try? JSONDecoder().decode([String: Double].self, from: data), LocalBookmarks.valid(values) else { return [:] }
        return values
    }() {
        didSet {
            if var undo = bookmarkEditUndo, !undo.invalidated, bookmarks[undo.id] != undo.expected {
                undo.invalidated = true
                bookmarkEditUndo = undo
            }
        }
    }
    @Published private(set) var bookmarkEditUndo: LocalBookmarkEditUndo?
    @Published private(set) var podcastProgress: [String: Double] = {
        guard let data = UserDefaults.standard.data(forKey: "onye.podcast.progress"),
              let values = try? JSONDecoder().decode([String: Double].self, from: data), PodcastProgress.valid(values) else { return [:] }
        return values
    }()
    private var bookmarkSeekID: UUID?
    private var restorationSeekID: UUID?
    private var resumeAfterSeek = false
    private var seekTimeoutTask: Task<Void, Never>?
    @Published var playlists: [LocalPlaylist] = {
        guard let data = UserDefaults.standard.data(forKey: "onye.playlists"),
              let decoded = try? JSONDecoder().decode([LocalPlaylist].self, from: data) else { return [] }
        return decoded
    }() {
        didSet {
            if var undo = playlistRemovalUndo,
               playlists.first(where: { $0.id == undo.playlistID })?.trackIDs != undo.expected,
               !undo.invalidated {
                undo.invalidated = true
                playlistRemovalUndo = undo
            }
            if var undo = playlistAddUndo,
               playlists.first(where: { $0.id == undo.playlistID })?.trackIDs != undo.expected,
               !undo.invalidated {
                undo.invalidated = true
                playlistAddUndo = undo
            }
            if var undo = playlistRelinkUndo,
               playlists.first(where: { $0.id == undo.playlistID })?.trackIDs != undo.expected,
               !undo.invalidated {
                undo.invalidated = true
                playlistRelinkUndo = undo
            }
            if var undo = playlistSortUndo,
               playlists.first(where: { $0.id == undo.playlistID })?.trackIDs != undo.expected,
               !undo.invalidated {
                undo.invalidated = true
                playlistSortUndo = undo
            }
        }
    }
    private var offlineInfo: [String: OfflineTrackInfo] = {
        guard let data = UserDefaults.standard.data(forKey: "onye.offline.info"),
              let decoded = try? JSONDecoder().decode([String: OfflineTrackInfo].self, from: data) else { return [:] }
        return decoded
    }() { didSet { filteredCache.clear() } }
    private let filteredCache = LastResultCache<LibraryFilterKey, [Track]>()
    private let artistCache = LastResultCache<String, [LocalArtistGroup]>()
    private let albumCache = LastResultCache<String, [LocalAlbumGroup]>()
    private let genreCache = LastResultCache<String, [LocalGenreGroup]>()
    private var importCancellation: ImportCancellation?
    private var activeImportID: UUID?
    private var networkMonitor: OnyeNetworkMonitor?
    private var shuffleNavigator = ShuffleNavigator()
    private var scrobbleProgress = ScrobbleProgress()
    private var localListenProgress = ScrobbleProgress()
    private var activeListenEventID: UUID?
    private var lastListenEventSeconds: Double = 0
    private var scrobbleTasks: [UUID: Task<Void, Never>] = [:]
    private var metadataTask: Task<Void, Never>?
    private var artworkTask: Task<Void, Never>?
    private var localArtworkTasks: [String: Task<Void, Never>] = [:]
    private var localArtworkTaskIDs: [String: UUID] = [:]
    private let artworkCache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 80
        cache.totalCostLimit = 48 * 1024 * 1024
        return cache
    }()
    private var activeDownload: BoundedDownload?
    private var activeDownloadID: UUID?
    private var downloadInterruptedByNetwork = false
    private var downloadCancelRequested = false
    private var sleepTimer: Timer?
    private var sleepTimerID: UUID?
    private var player: AVPlayer?
    var audioLabProcessor: AudioLabDSPProcessor?
    private var activeServerReplayGain = ReplayGainTags()
    private var activeLocalReplayGain = PlaybackGainSnapshot()
    private var endObserver: NSObjectProtocol?
    private var playbackFailureObserver: NSObjectProtocol?
    private var playerTimeControlObserver: NSKeyValueObservation?
    private var timeObserver: Any?
    private var interruptionObserver: NSObjectProtocol?
    private var routeObserver: NSObjectProtocol?
    private var mediaResetObserver: NSObjectProtocol?
    private var itemStatusObserver: NSKeyValueObservation?
    private var interruptionState = AudioInterruptionState()
    private var lastNowPlayingSecond = -1
    private var lastSavedSecond = -1
    private let folder: URL
    var importScratchDirectory: URL { folder }

    init() {
        // Tệp tạm có thể còn sau khi app bị hệ thống dừng; không đụng thư viện Music.
        Task.detached(priority: .utility) {
            StaleDownloadCleanup.clean(directory: FileManager.default.temporaryDirectory)
        }
        folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Music", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            reload()
        } catch { errorMessage = error.localizedDescription }
        configureRemoteControls()
        observeAudioInterruptions()
        observeAudioRoute()
        observeMediaServicesReset()
        networkMonitor = OnyeNetworkMonitor { [weak self] snapshot in
            Task { @MainActor in self?.updateNetwork(snapshot) }
        }
        restoreSession()
    }

    private func updateNetwork(_ snapshot: NetworkSnapshot) {
        network = snapshot
        if wifiOnlyDownloads, activeDownload != nil, !snapshot.permitsWifiOnlyDownload {
            downloadInterruptedByNetwork = true
            activeDownload?.cancel()
        }
    }

    func setScrobbleEnabled(_ enabled: Bool) {
        scrobbleEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: "onye.subsonic.scrobble")
        scrobbleProgress = ScrobbleProgress()
        if !enabled {
            for task in scrobbleTasks.values { task.cancel() }
            scrobbleTasks.removeAll()
        }
    }

    private func reportListening(_ url: URL?) {
        guard scrobbleEnabled, let url = url else { return }
        let id = UUID()
        scrobbleTasks[id] = Task { [weak self] in
            defer { self?.scrobbleTasks.removeValue(forKey: id) }
            do { try await RemoteFavoriteClient.update(url: url) }
            catch { /* Không ghi URL có token, không thử lại tự động. */ }
        }
    }

    private func rememberPlay(_ track: Track) {
        // Chỉ ghi lịch sử nhạc cục bộ; URL và token máy chủ không được lưu.
        guard localIndex.matches(track) else { return }
        recentIDs.removeAll { $0 == track.id }
        recentIDs.insert(track.id, at: 0)
        if recentIDs.count > 100 { recentIDs = Array(recentIDs.prefix(100)) }
        UserDefaults.standard.set(recentIDs, forKey: "onye.recent")
    }

    func clearRecent() {
        recentIDs = []
        UserDefaults.standard.removeObject(forKey: "onye.recent")
    }

    func removeRecent(_ ids: Set<String>) {
        recentIDs.removeAll { ids.contains($0) }
        UserDefaults.standard.set(recentIDs, forKey: "onye.recent")
    }

    var ambiguousLibraryIDCount: Int {
        localIndex.ambiguous.count
    }

    var recentTracks: [Track] {
        let available = localIndex.unique
        return LibraryRules.unique(recentIDs, key: { $0 }).compactMap { available[$0] }
    }

    private func persistPlayCounts() {
        if let data = try? JSONEncoder().encode(localPlayCounts) { UserDefaults.standard.set(data, forKey: "onye.playCounts") }
    }

    private func recordLocalListen(_ track: Track) {
        guard localIndex.matches(track) else { return }
        LocalPlayCounts.increment(track.id, counts: &localPlayCounts)
        if localPlayCounts[track.id] != nil {
            let timestamp = Date().timeIntervalSince1970
            LocalLastListens.record(track.id, at: timestamp, values: &localLastListens)
            persistLastListens()
            recordListenEvent(filename: track.id, timestamp: timestamp, seconds: localListenProgress.listened)
        }
        persistPlayCounts()
    }

    private func recordListenEvent(filename: String, timestamp: Double, seconds: Double) {
        activeListenEventID = nil
        guard seconds.isFinite, seconds >= 0, case .enabled(let events) = localListenEventsState else { return }
        let duration = min(seconds, LocalListenEvents.maximumListenedSeconds)
        let event = LocalListenEvent(id: UUID(), filename: filename, timestamp: timestamp, listenedSeconds: duration)
        guard let updated = LocalListenEvents.adding(event, to: events) else { return }
        if LocalListenEvents.write(updated, expected: .enabled(events), defaults: .standard) {
            localListenEventsState = .enabled(updated)
            activeListenEventID = event.id
            lastListenEventSeconds = duration
        } else { localListenEventsState = LocalListenEvents.read(.standard) }
    }

    /// Ghi theo lô 15 giây hoặc khi dừng/đổi bài. Không khôi phục lượt đã xóa/tắt.
    private func flushListenEventDuration(force: Bool = false) {
        guard let id = activeListenEventID, let track = current, localIndex.matches(track),
              case .enabled(let events) = localListenEventsState else { return }
        let seconds = min(localListenProgress.listened, LocalListenEvents.maximumListenedSeconds)
        guard seconds.isFinite, seconds > lastListenEventSeconds,
              force || seconds - lastListenEventSeconds >= 15 else { return }
        guard let updated = LocalListenEvents.updatingDuration(id: id, filename: track.id, seconds: seconds, in: events) else {
            activeListenEventID = nil; return
        }
        if LocalListenEvents.write(updated, expected: .enabled(events), defaults: .standard) {
            localListenEventsState = .enabled(updated)
            lastListenEventSeconds = seconds
        } else {
            activeListenEventID = nil
            localListenEventsState = LocalListenEvents.read(.standard)
        }
    }

    func refreshListenEventState() { localListenEventsState = LocalListenEvents.read(.standard) }

    func enableListenEvents() -> Bool {
        guard localListenEventsState == .disabled,
              LocalListenEvents.write([], expected: .disabled, defaults: .standard) else {
            refreshListenEventState(); return false
        }
        localListenEventsState = .enabled([])
        return true
    }

    func clearListenEvents(expected: [LocalListenEvent]) -> Bool {
        guard localListenEventsState == .enabled(expected),
              LocalListenEvents.write([], expected: .enabled(expected), defaults: .standard) else {
            refreshListenEventState(); return false
        }
        localListenEventsState = .enabled([])
        return true
    }

    func removeListenEvents(_ plan: LocalListenEventRemovalPlan) -> Bool {
        let ids = Set(plan.selected.map(\.id))
        guard let verified = LocalListenEventRemoval.plan(events: plan.before, ids: ids),
              verified.selected == plan.selected, verified.after == plan.after,
              localListenEventsState == .enabled(plan.before),
              LocalListenEvents.write(plan.after, expected: .enabled(plan.before), defaults: .standard) else {
            refreshListenEventState(); return false
        }
        localListenEventsState = .enabled(plan.after)
        return true
    }

    func disableListenEvents(expected: [LocalListenEvent]) -> Bool {
        guard localListenEventsState == .enabled(expected), LocalListenEvents.disable(expected: expected, defaults: .standard) else {
            refreshListenEventState(); return false
        }
        localListenEventsState = .disabled
        return true
    }

    private func persistLastListens() {
        if let data = try? JSONEncoder().encode(localLastListens) { UserDefaults.standard.set(data, forKey: "onye.lastListens") }
    }

    func clearLocalPlayCounts() {
        localLastListens = [:]
        UserDefaults.standard.removeObject(forKey: "onye.lastListens")
        localPlayCounts = [:]
        UserDefaults.standard.removeObject(forKey: "onye.playCounts")
    }

    func clearLocalStatistics(ids: [String]) -> LocalStatisticsRemoval? {
        let plan = LocalStatisticsPolicy.remove(ids: ids, counts: localPlayCounts, lastListens: localLastListens)
        guard let countData = try? JSONEncoder().encode(plan.counts),
              let timeData = try? JSONEncoder().encode(plan.lastListens) else { return nil }
        if plan.removed > 0 {
            UserDefaults.standard.set(countData, forKey: "onye.playCounts")
            UserDefaults.standard.set(timeData, forKey: "onye.lastListens")
            localPlayCounts = plan.counts
            localLastListens = plan.lastListens
        }
        return plan
    }

    var missingStatisticsIDs: [String] {
        let available = Set(tracks.map(\.id))
        return Set(localPlayCounts.keys).union(localLastListens.keys).subtracting(available).sorted()
    }

    func listeningReportRows() -> [ListeningReportRow] {
        let available = localIndex.unique
        let ids = Set(localPlayCounts.keys).union(localLastListens.keys).sorted()
        return ids.map { id in
            let track = available[id]
            return ListeningReportRow(id: id, title: track.map { displayTitle($0) } ?? "",
                                      artist: track.map { displayArtist($0) } ?? "", album: track.map { displayAlbum($0) } ?? "",
                                      available: track != nil, count: localPlayCounts[id], lastListen: localLastListens[id])
        }
    }

    var mostPlayedTracks: [Track] {
        let byID = localIndex.unique
        return LocalPlayCounts.rankedIDs(available: Array(byID.keys), counts: localPlayCounts).compactMap { byID[$0] }
    }

    private func savePodcastProgress() {
        guard PlaybackStateRules.canCapturePosition(restorationPending: restorationSeekID != nil, bookmarkPending: bookmarkSeekID != nil, loopPending: abSeekID != nil),
              let current = current, let id = current.stableID,
              let updated = PodcastProgress.setting(id: id, position: position, in: podcastProgress),
              let data = try? JSONEncoder().encode(updated) else { return }
        UserDefaults.standard.set(data, forKey: "onye.podcast.progress")
        podcastProgress = updated
    }

    func removePodcastProgress(_ id: String) {
        guard PodcastProgress.validID(id) else { return }
        var updated = podcastProgress
        updated.removeValue(forKey: id)
        guard let data = try? JSONEncoder().encode(updated) else { return }
        UserDefaults.standard.set(data, forKey: "onye.podcast.progress")
        podcastProgress = updated
    }

    private func saveSession() {
        // Không ghi vị trí trong khi bất kỳ lần seek nào chưa được AVPlayer xác nhận.
        guard PlaybackStateRules.canCapturePosition(restorationPending: restorationSeekID != nil, bookmarkPending: bookmarkSeekID != nil, loopPending: abSeekID != nil),
              let current = current else { return }
        savePodcastProgress()
        // Không lưu phiên nhạc từ server: URL chứa token không thể khôi phục an toàn.
        guard current.stableID == nil else {
            UserDefaults.standard.removeObject(forKey: "onye.session")
            return
        }
        let local = queue.filter { $0.stableID == nil }.map(\.id)
        let ids = PlaybackSnapshotRules.queue(local, current: current.id, available: Set(local).union([current.id]))
        let snapshot = PlaybackSnapshot(currentID: current.id, queueIDs: ids,
                                        position: PlaybackSnapshotRules.position(position), shuffle: shuffle, repeatMode: repeatMode)
        let encoder = JSONEncoder()
        if let data = try? encoder.encode(snapshot), data.count <= PlaybackSnapshotRules.maximumDataBytes {
            UserDefaults.standard.set(data, forKey: "onye.session")
        } else {
            // Tránh giữ phiên cũ nếu hàng đợi vượt giới hạn lưu trữ.
            let fallback = PlaybackSnapshot(currentID: current.id, queueIDs: [current.id], position: snapshot.position,
                                            shuffle: shuffle, repeatMode: repeatMode)
            if let data = try? encoder.encode(fallback) { UserDefaults.standard.set(data, forKey: "onye.session") }
            else { UserDefaults.standard.removeObject(forKey: "onye.session") }
        }
    }

    private func sessionSnapshot() -> PlaybackSnapshot? {
        guard let data = UserDefaults.standard.data(forKey: "onye.session"),
              data.count <= PlaybackSnapshotRules.maximumDataBytes else { return nil }
        return try? JSONDecoder().decode(PlaybackSnapshot.self, from: data)
    }

    func savedSessionPreview() -> PlaybackSnapshotRules.Preview? {
        guard let snapshot = sessionSnapshot() else { return nil }
        return localIndex.preview(snapshot)
    }

    var hasSavedSession: Bool { UserDefaults.standard.object(forKey: "onye.session") != nil }
    func savedSessionToken() -> Data? {
        guard let data = UserDefaults.standard.data(forKey: "onye.session"), data.count <= PlaybackSnapshotRules.maximumDataBytes else { return nil }
        return data
    }

    func savedSessionRemovalToken() -> NSObject? { SavedSessionRemoval.token(in: UserDefaults.standard) }
    @discardableResult
    func clearSavedSession(expected: NSObject) -> Bool { SavedSessionRemoval.remove(expected: expected, in: UserDefaults.standard) }

    @discardableResult
    func localFileSnapshot(id: String) -> AudioDeletionSnapshot? {
        guard LibraryOperationPolicy.canRestore(isImporting: isImporting, isDownloading: isDownloading, isBulkDownloading: isBulkDownloading),
              let track = localIndex.unique[id] else { return nil }
        return AudioDeletionPolicy.capture(track.url, folder: folder)
    }

    func restoreSession(expected: Data? = nil, expectedQueue: [String]? = nil, expectedFile: AudioDeletionSnapshot? = nil) -> Bool {
        if let expected = expected, savedSessionToken() != expected { return false }
        guard let snapshot = sessionSnapshot() else { return false }
        return restoreSnapshot(snapshot, expectedQueue: expectedQueue, expectedFile: expectedFile)
    }

    private func restoreSnapshot(_ snapshot: PlaybackSnapshot, expectedQueue: [String]? = nil, expectedFile: AudioDeletionSnapshot? = nil) -> Bool {
        guard let preview = localIndex.preview(snapshot),
              expectedQueue == nil || preview.queueIDs == expectedQueue else { return false }
        let available = localIndex.unique
        guard LibraryOperationPolicy.canRestore(isImporting: isImporting, isDownloading: isDownloading, isBulkDownloading: isBulkDownloading),
              let selected = available[preview.currentID], AudioLibraryScan.isAvailable(selected.url, in: folder) else { return false }
        if let expected = expectedFile {
            guard expected.url == selected.url.standardizedFileURL, AudioDeletionPolicy.matches(expected, folder: folder) else { return false }
        }
        queue = preview.queueIDs.compactMap { available[$0] }
        shuffle = preview.shuffle
        shuffleNavigator.reset(queue: queue.map(\.id), current: selected.id)
        repeatMode = preview.repeatMode
        start(selected, autoplay: false)
        requestRestorationSeek(preview.position)
        return true
    }

    private func namedSessionStorageValid() -> Bool {
        guard let stored = UserDefaults.standard.object(forKey: "onye.named.sessions") else { return true }
        guard let data = stored as? Data, data.count <= NamedPlaybackSessions.maximumDataBytes,
              let values = try? JSONDecoder().decode([NamedPlaybackSession].self, from: data) else { return false }
        return NamedPlaybackSessions.valid(values) && values == namedSessions
    }

    func namedSessionCapture() -> NamedSessionCapture? {
        guard PlaybackStateRules.canCapturePosition(restorationPending: restorationSeekID != nil, bookmarkPending: bookmarkSeekID != nil, loopPending: abSeekID != nil),
              let current = current, current.stableID == nil, AudioLibraryScan.isAvailable(current.url, in: folder) else { return nil }
        return NamedPlaybackSessions.capture(current: current.id,
            queue: queue.map { QueuePlaylistItem(id: $0.id, isLocal: $0.stableID == nil) },
            available: localIndex.available, position: position,
            shuffle: shuffle, repeatMode: repeatMode)
    }

    func saveNamedSession(_ capture: NamedSessionCapture, name: String) -> Bool {
        guard namedSessionStorageValid(), namedSessions.count < NamedPlaybackSessions.maximum,
              let current = namedSessionCapture(), NamedPlaybackSessions.sameStructure(capture.snapshot, current.snapshot),
              capture.skippedRemote == current.skippedRemote, capture.skippedUnavailable == current.skippedUnavailable,
              capture.skippedDuplicates == current.skippedDuplicates else { return false }
        let record = NamedPlaybackSession(id: UUID(), name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                                          savedAt: Date().timeIntervalSince1970, snapshot: capture.snapshot)
        let updated = namedSessions + [record]
        guard NamedPlaybackSessions.valid(updated), let data = try? JSONEncoder().encode(updated), data.count <= NamedPlaybackSessions.maximumDataBytes else { return false }
        UserDefaults.standard.set(data, forKey: "onye.named.sessions")
        namedSessions = updated
        return true
    }

    func namedSessionPreview(_ record: NamedPlaybackSession) -> PlaybackSnapshotRules.Preview? {
        localIndex.preview(record.snapshot)
    }

    func restoreNamedSession(_ expected: NamedPlaybackSession, expectedQueue: [String], expectedFile: AudioDeletionSnapshot) -> Bool {
        guard namedSessionStorageValid(), namedSessions.contains(expected) else { return false }
        return restoreSnapshot(expected.snapshot, expectedQueue: expectedQueue, expectedFile: expectedFile)
    }

    func deleteNamedSession(_ expected: NamedPlaybackSession) -> Bool {
        guard namedSessionStorageValid(), namedSessions.contains(expected) else { return false }
        let updated = namedSessions.filter { $0.id != expected.id }
        guard let data = try? JSONEncoder().encode(updated), data.count <= NamedPlaybackSessions.maximumDataBytes else { return false }
        UserDefaults.standard.set(data, forKey: "onye.named.sessions")
        namedSessions = updated
        return true
    }

    private func configureRemoteControls() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.resume() }
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.pause() }
            return .success
        }
        center.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.next() }
            return .success
        }
        center.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.previous() }
            return .success
        }
        configureJumpCommands()
        center.skipForwardCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.jump(forward: true) }
            return .success
        }
        center.skipBackwardCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.jump(forward: false) }
            return .success
        }
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent, event.positionTime.isFinite else { return .commandFailed }
            let value = event.positionTime
            Task { @MainActor in self?.seek(to: value) }
            return .success
        }
    }

    private func configureJumpCommands() {
        let center = MPRemoteCommandCenter.shared()
        let interval = NSNumber(value: jumpSeconds)
        center.skipForwardCommand.isEnabled = true
        center.skipBackwardCommand.isEnabled = true
        center.skipForwardCommand.preferredIntervals = [interval]
        center.skipBackwardCommand.preferredIntervals = [interval]
    }

    func setJumpSeconds(_ value: Int) {
        guard PlaybackJumpPolicy.supportedIntervals.contains(value) else { return }
        jumpSeconds = value
        UserDefaults.standard.set(value, forKey: "onye.jumpSeconds")
        configureJumpCommands()
    }

    func jump(forward: Bool) {
        let delta = Double(jumpSeconds) * (forward ? 1 : -1)
        guard player != nil, let target = PlaybackJumpPolicy.target(position: position, duration: duration, seconds: delta) else {
            errorMessage = "Chưa biết thời lượng hoặc nguồn hiện tại không hỗ trợ tua."
            return
        }
        seek(to: target)
    }

    private func observeAudioInterruptions() {
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification, object: AVAudioSession.sharedInstance(), queue: .main
        ) { [weak self] notification in
            let rawType = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            let rawOptions = notification.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            Task { @MainActor in
                guard let self = self, let rawType = rawType,
                      let type = AVAudioSession.InterruptionType(rawValue: rawType) else { return }
                if type == .began {
                    guard !self.interruptionState.active else { return }
                    let wasPlaying = self.isPlaying
                    self.pause()
                    self.interruptionState.begin(wasPlaying: wasPlaying)
                } else if type == .ended {
                    let shouldResume = AVAudioSession.InterruptionOptions(rawValue: rawOptions).contains(.shouldResume)
                    let expired = SleepTimerPolicy.hasExpired(self.sleepEnd, now: Date())
                    let mayResume = self.interruptionState.end(systemAllowsResume: shouldResume, sleepExpired: expired)
                    if expired { self.enforceSleepDeadline() }
                    else if mayResume { self.resume() }
                }
            }
        }
    }

    private func observeAudioRoute() {
        routeObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.routeChangeNotification, object: AVAudioSession.sharedInstance(), queue: .main
        ) { [weak self] notification in
            let raw = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
            guard raw == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue else { return }
            Task { @MainActor in
                guard let self = self else { return }
                // Cả khi đã dừng do gián đoạn cũng phải hủy ý định tự phát lại.
                self.pause()
            }
        }
    }

    private func observeMediaServicesReset() {
        mediaResetObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.mediaServicesWereResetNotification, object: AVAudioSession.sharedInstance(), queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.handleMediaServicesReset() }
        }
    }

    private func handleMediaServicesReset() {
        // Không tự phát lại sau khi dịch vụ âm thanh được khởi động lại.
        interruptionState.reset()
        let pending = !PlaybackStateRules.canCapturePosition(restorationPending: restorationSeekID != nil, bookmarkPending: bookmarkSeekID != nil, loopPending: abSeekID != nil)
        let restoredPosition = pending ? PlaybackStateRules.safeResumePosition(PlaybackStateRules.observedPosition(player?.currentTime().seconds)) : PlaybackStateRules.safeResumePosition(position)
        if SleepTimerPolicy.hasExpired(sleepEnd, now: Date()) { enforceSleepDeadline() }
        guard let track = current else {
            do { try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default) }
            catch { errorMessage = "Không thể cấu hình lại âm thanh sau khi iOS khởi động lại dịch vụ." }
            isPlaying = false
            isBuffering = false
            canRetryPlayback = false
            updateNowPlaying()
            return
        }
        start(track, autoplay: false, preserveListeningProgress: true)
        requestRestorationSeek(restoredPosition)
        saveSession()
        errorMessage = "Dịch vụ âm thanh iOS đã khởi động lại. Nhấn phát để tiếp tục; vị trí có thể không chính xác với luồng trực tuyến."
    }

    private func updateNowPlaying() {
        guard let current = current else { MPNowPlayingInfoCenter.default().nowPlayingInfo = nil; return }
        var info: [String: Any] = [MPMediaItemPropertyTitle: displayTitle(current),
                                   MPNowPlayingInfoPropertyElapsedPlaybackTime: position,
                                   MPNowPlayingInfoPropertyPlaybackRate: isPlaying && !resumeAfterSeek ? Double(playbackRate) : 0.0]
        if let artist = effectiveArtist(current) { info[MPMediaItemPropertyArtist] = artist }
        if let album = effectiveAlbum(current) { info[MPMediaItemPropertyAlbumTitle] = album }
        if let image = artwork(for: current.id) {
            info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
        }
        if duration > 0 { info[MPMediaItemPropertyPlaybackDuration] = duration }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    private func backupPlaybackPreferences() -> PlaybackPreferencesBackup {
        let defaults = UserDefaults.standard
        let rawSort = defaults.string(forKey: "onye.library.sort")
        let sort = rawSort.flatMap(LibrarySort.init(rawValue:)) ?? .filename
        let autoFollow = (defaults.object(forKey: "onye.lyrics.autoFollow") as? Bool) ?? true
        let highlight = (defaults.object(forKey: "onye.lyrics.wordHighlight") as? Bool) ?? true
        return PlaybackPreferencesBackup(speed: PlaybackSpeed.valid(playbackRate) ? playbackRate : 1,
            pitchMode: playbackPitchMode.rawValue, jumpSeconds: PlaybackJumpPolicy.interval(jumpSeconds),
            replayGainMode: replayGainMode.rawValue, volumePercent: PlayerVolumePolicy.percentage(playerVolumePercent),
            sleepFade: sleepFadeEnabled, lyricAutoFollow: autoFollow, lyricWordHighlight: highlight, librarySort: sort.rawValue)
    }

    private func restorePlaybackPreferences(_ settings: PlaybackPreferencesBackup) {
        guard settings.isValid else { return }
        // Không đổi âm lượng/cao độ khi đang phát để tránh tăng âm đột ngột.
        if isPlaying { pause() }
        setPlayerVolume(settings.volumePercent)
        setPlaybackRate(settings.speed)
        setPlaybackPitchMode(PlaybackPitchMode(rawValue: settings.pitchMode) ?? .system)
        setJumpSeconds(settings.jumpSeconds)
        setReplayGainMode(ReplayGainMode(rawValue: settings.replayGainMode) ?? .off)
        sleepFadeEnabled = settings.sleepFade
        UserDefaults.standard.set(settings.lyricAutoFollow, forKey: "onye.lyrics.autoFollow")
        UserDefaults.standard.set(settings.lyricWordHighlight, forKey: "onye.lyrics.wordHighlight")
        UserDefaults.standard.set(settings.librarySort, forKey: "onye.library.sort")
    }

    func makeBackup() throws -> Data {
        guard namedSessionStorageValid(), BackupStorageAudit.problems(defaults: UserDefaults.standard).isEmpty else { throw OfflineDownloadError.invalidResponse }
        let preferences = UserDefaults.standard.dictionaryRepresentation()
        var savedLyrics: [String: String] = [:]
        var offsets: [String: Double] = [:]
        for (key, value) in preferences {
            if key.hasPrefix("onye.lrc.offset."), let number = value as? NSNumber, number.doubleValue.isFinite {
                offsets[key] = number.doubleValue
            } else if key.hasPrefix("onye.lrc."), !key.hasPrefix("onye.lrc.offset."), let text = value as? String {
                savedLyrics[key] = text
            }
        }
        let backup = LibraryBackup(version: 1, playlists: playlists, favorites: Array(favorites).sorted(),
                                   recentIDs: recentIDs, offlineInfo: offlineInfo, lyrics: savedLyrics, lyricOffsets: offsets,
                                   trackOverrides: trackOverrides, playCounts: localPlayCounts, lastListens: localLastListens, bookmarks: bookmarks, smartCollections: smartCollections, playbackPreferences: backupPlaybackPreferences(), podcastProgress: podcastProgress, downloadQuotaGiB: downloadQuotaGiB, namedSessions: namedSessions)
        guard backup.isValid() else { throw OfflineDownloadError.invalidResponse }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(backup)
        guard data.count <= 10_000_000 else { throw OfflineDownloadError.tooLarge }
        return data
    }

    func restoreBackup(_ backup: LibraryBackup) {
        guard backup.isValid(), LibraryOperationPolicy.canRestore(isImporting: isImporting, isDownloading: isDownloading, isBulkDownloading: isBulkDownloading) else { return }
        if let preferences = backup.playbackPreferences { restorePlaybackPreferences(preferences) }
        if let quota = backup.downloadQuotaGiB { setDownloadQuota(quota) }
        playlists = backup.playlists
        favorites = Set(backup.favorites)
        recentIDs = backup.recentIDs
        offlineInfo = backup.offlineInfo
        trackOverrides = BackupRestorePolicy.replacement(backup.trackOverrides, keeping: trackOverrides)
        batchOverrideUndo = nil
        playlistRemovalUndo = nil
        playlistSortUndo = nil
        playlistAddUndo = nil
        playlistRelinkUndo = nil
        localPlayCounts = BackupRestorePolicy.replacement(backup.playCounts, keeping: localPlayCounts)
        localLastListens = BackupRestorePolicy.replacement(backup.lastListens, keeping: localLastListens)
        bookmarkEditUndo = nil
        bookmarks = BackupRestorePolicy.replacement(backup.bookmarks, keeping: bookmarks)
        if let sessions = backup.namedSessions, let data = try? JSONEncoder().encode(sessions), data.count <= NamedPlaybackSessions.maximumDataBytes {
            UserDefaults.standard.set(data, forKey: "onye.named.sessions")
            namedSessions = sessions
        }
        if let progress = backup.podcastProgress, let data = try? JSONEncoder().encode(progress) {
            UserDefaults.standard.set(data, forKey: "onye.podcast.progress")
            podcastProgress = progress
        }
        // Bản sao phiên bản cũ chưa có mục này: giữ nguyên để tránh xóa ngoài ý muốn.
        if let saved = backup.smartCollections, let data = try? JSONEncoder().encode(saved) {
            UserDefaults.standard.set(data, forKey: "onye.smart.collections")
            smartCollections = saved
        }
        persistBookmarks()
        persistPlayCounts()
        persistLastListens()
        if let data = try? JSONEncoder().encode(trackOverrides) { UserDefaults.standard.set(data, forKey: "onye.track.overrides") }
        savePlaylists()
        UserDefaults.standard.set(Array(favorites), forKey: "onye.favorites")
        UserDefaults.standard.set(recentIDs, forKey: "onye.recent")
        if let data = try? JSONEncoder().encode(offlineInfo) { UserDefaults.standard.set(data, forKey: "onye.offline.info") }
        for key in UserDefaults.standard.dictionaryRepresentation().keys where key.hasPrefix("onye.lrc.") {
            UserDefaults.standard.removeObject(forKey: key)
        }
        for (key, text) in backup.lyrics { UserDefaults.standard.set(text, forKey: key) }
        for (key, value) in backup.lyricOffsets { UserDefaults.standard.set(value, forKey: key) }
        metadataTask?.cancel()
        let localIDs = Set(tracks.map(\.id))
        metadata = metadata.filter { !localIDs.contains($0.key) }
        reload()
        refreshSleepFade()
        updateNowPlaying()
    }

    func reload() {
        do {
            // Chỉ thay danh sách sau khi toàn bộ lần quét thành công; lỗi giữ trạng thái trước đó.
            tracks = try AudioLibraryScan.entries(in: folder).map { entry in
                Track(url: entry.url, fileCreatedAt: entry.createdAt)
            }.sorted {
                $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending
            }
            loadMetadata()
        } catch { errorMessage = error.localizedDescription }
    }

    func manuallyRefreshLibrary() {
        guard LibraryOperationPolicy.canManuallyRefresh(isImporting: isImporting, isDownloading: isDownloading, isBulkDownloading: isBulkDownloading) else {
            errorMessage = "Đang nhập hoặc tải nhạc; hãy làm mới sau khi hoàn tất."
            return
        }
        reload()
    }

    /// ImageIO giải mã và thu nhỏ trên task nền; không truyền UIImage qua actor.
    nonisolated static func thumbnailJPEG(_ data: Data) -> Data? {
        guard data.count <= 8_000_000,
              let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                       kCGImageSourceCreateThumbnailWithTransform: true,
                                       kCGImageSourceThumbnailMaxPixelSize: 600]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        let result = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(result as CFMutableData, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return result as Data
    }

    private func coverOverrideURL(_ id: String) -> URL {
        folder.deletingLastPathComponent().appendingPathComponent("OnyeArtwork", isDirectory: true)
            .appendingPathComponent(CoverOverrideStore.filename(for: id))
    }

    var playlistCoverDirectory: URL {
        folder.deletingLastPathComponent().appendingPathComponent("OnyePlaylistArtwork", isDirectory: true)
    }

    private func playlistCoverURL(_ id: UUID) -> URL {
        playlistCoverDirectory.appendingPathComponent(PlaylistCoverStyle.filename(id))
    }

    func orphanPlaylistCoverForExport(_ item: OrphanPlaylistCover) async -> Data? {
        guard !playlists.contains(where: { $0.id == item.playlistID }),
              item.filename == PlaylistCoverStyle.filename(item.playlistID) else { return nil }
        let url = playlistCoverDirectory.appendingPathComponent(item.filename)
        let data = await Task.detached(priority: .utility) { () -> Data? in
            guard OrphanPlaylistCovers.candidate(url, referenced: [], now: Date()) == item,
                  let bytes = try? BoundedFileReader.read(url, maximum: CoverOverrideStore.maximumOutputBytes),
                  OrphanPlaylistCovers.candidate(url, referenced: [], now: Date()) == item else { return nil }
            return bytes
        }.value
        guard !Task.isCancelled, !playlists.contains(where: { $0.id == item.playlistID }),
              let bytes = data, UIImage(data: bytes) != nil else { return nil }
        return bytes
    }

    func removeOrphanPlaylistCover(_ item: OrphanPlaylistCover) -> Bool {
        guard !playlists.contains(where: { $0.id == item.playlistID }) else { return false }
        do { try OrphanPlaylistCovers.remove(item, directory: playlistCoverDirectory); playlistCoverRevision &+= 1; return true }
        catch { return false }
    }

    func playlistCoverToken(_ id: UUID) -> PlaylistCoverToken {
        let url = playlistCoverURL(id)
        guard FileManager.default.fileExists(atPath: url.path) else { return .missing }
        guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]),
              values.isRegularFile == true, values.isSymbolicLink != true,
              let data = try? BoundedFileReader.read(url, maximum: CoverOverrideStore.maximumOutputBytes), !data.isEmpty else { return .unreadable }
        return .bytes(data)
    }

    func playlistCoverData(_ id: UUID) async -> Data? {
        guard playlists.contains(where: { $0.id == id }) else { return nil }
        let url = playlistCoverURL(id)
        let data = await Task.detached(priority: .utility) { try? BoundedFileReader.read(url, maximum: CoverOverrideStore.maximumOutputBytes) }.value
        guard !Task.isCancelled, playlists.contains(where: { $0.id == id }), let data = data, !data.isEmpty else { return nil }
        return data
    }

    func setPlaylistCoverStyle(_ style: PlaylistCoverStyle, id: UUID) -> Bool {
        guard style != .photo, let index = playlists.firstIndex(where: { $0.id == id }) else { return false }
        var updated = playlists
        updated[index].coverStyle = style.rawValue
        guard let data = try? JSONEncoder().encode(updated) else { return false }
        UserDefaults.standard.set(data, forKey: "onye.playlists")
        playlists = updated
        playlistCoverRevision &+= 1
        return true
    }

    func setPlaylistCoverPhoto(_ photo: Data, id: UUID, expected: PlaylistCoverToken, expectedPlaylist: LocalPlaylist) -> Bool {
        guard let index = playlists.firstIndex(where: { $0.id == id }),
              PlaylistCoverPolicy.sameTarget(playlists[index], expectedPlaylist), expected != .unreadable,
              playlistCoverToken(id) == expected, !photo.isEmpty, photo.count <= CoverOverrideStore.maximumOutputBytes,
              UIImage(data: photo) != nil else { return false }
        var updated = playlists
        updated[index].coverStyle = PlaylistCoverStyle.photo.rawValue
        guard let encoded = try? JSONEncoder().encode(updated) else { return false }
        let url = playlistCoverURL(id)
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try photo.write(to: url, options: .atomic)
        } catch { return false }
        UserDefaults.standard.set(encoded, forKey: "onye.playlists")
        playlists = updated
        playlistCoverRevision &+= 1
        return true
    }

    func deletePlaylistCoverPhoto(_ id: UUID, expected: PlaylistCoverToken, expectedPlaylist: LocalPlaylist) -> Bool {
        guard let index = playlists.firstIndex(where: { $0.id == id }),
              PlaylistCoverPolicy.sameTarget(playlists[index], expectedPlaylist), expected != .unreadable,
              expected != .missing, playlistCoverToken(id) == expected else { return false }
        var updated = playlists
        if updated[index].coverStyle == PlaylistCoverStyle.photo.rawValue { updated[index].coverStyle = PlaylistCoverStyle.gradient.rawValue }
        guard let encoded = try? JSONEncoder().encode(updated) else { return false }
        do { try FileManager.default.removeItem(at: playlistCoverURL(id)) } catch { return false }
        UserDefaults.standard.set(encoded, forKey: "onye.playlists")
        playlists = updated
        playlistCoverRevision &+= 1
        return true
    }

    func hasCoverOverride(_ track: Track) -> Bool {
        track.stableID == nil && FileManager.default.fileExists(atPath: coverOverrideURL(track.id).path)
    }

    func coverOverrideForExport(_ track: Track) async -> Data? {
        guard localIndex.matches(track) else { return nil }
        let url = coverOverrideURL(track.id)
        let data = await Task.detached(priority: .utility) {
            try? BoundedFileReader.read(url, maximum: CoverOverrideStore.maximumOutputBytes)
        }.value
        guard !Task.isCancelled, localIndex.matches(track),
              let data = data, !data.isEmpty, UIImage(data: data) != nil else { return nil }
        return data
    }

    func setCoverOverride(_ data: Data, for track: Track) -> Bool {
        guard localIndex.matches(track),
              !data.isEmpty, data.count <= CoverOverrideStore.maximumOutputBytes, let image = UIImage(data: data) else { return false }
        let url = coverOverrideURL(track.id)
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: url, options: .atomic)
        } catch { return false }
        localArtworkTasks[track.id]?.cancel()
        localArtworkTasks.removeValue(forKey: track.id)
        localArtworkTaskIDs.removeValue(forKey: track.id)
        objectWillChange.send()
        cacheArtwork(image, trackID: track.id)
        if current?.id == track.id { updateNowPlaying() }
        return true
    }

    func removeCoverOverride(for track: Track) -> Bool {
        guard localIndex.matches(track) else { return false }
        let url = coverOverrideURL(track.id)
        do { if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) } }
        catch { return false }
        localArtworkTasks[track.id]?.cancel()
        localArtworkTasks.removeValue(forKey: track.id)
        localArtworkTaskIDs.removeValue(forKey: track.id)
        artworkCache.removeObject(forKey: track.id as NSString)
        objectWillChange.send()
        ensureLocalArtwork(for: track)
        if current?.id == track.id { updateNowPlaying() }
        return true
    }

    private func loadRemoteArtwork(for track: Track) {
        artworkTask?.cancel()
        guard let url = track.artworkURL, artwork(for: track.id) == nil else { return }
        artworkTask = Task { [weak self] in
            do {
                // Tải vào tệp tạm có giới hạn trước khi giải mã, không đưa toàn bộ phản hồi vào RAM.
                let transfer = BoundedDownload(maximum: 8_000_000) { _, _ in }
                let (temporary, http) = try await transfer.start(url: url)
                defer { try? FileManager.default.removeItem(at: temporary) }
                guard !Task.isCancelled, let mime = http.mimeType?.lowercased(), mime.hasPrefix("image/") else { return }
                let thumbnail = await Task.detached(priority: .utility) {
                    guard let data = try? BoundedFileReader.read(temporary, maximum: 8_000_000) else { return nil as Data? }
                    return Self.thumbnailJPEG(data)
                }.value
                guard !Task.isCancelled, let thumbnail = thumbnail, let image = UIImage(data: thumbnail),
                      let self = self, self.current?.id == track.id else { return }
                self.applyRemoteArtwork(image, trackID: track.id)
            } catch {
                // URL chứa token: không in hoặc hiện lỗi chi tiết từ URLSession.
            }
        }
    }

    func artwork(for trackID: String) -> UIImage? {
        artworkCache.object(forKey: trackID as NSString)
    }

    private func cacheArtwork(_ image: UIImage, trackID: String) {
        let width = image.cgImage?.width ?? Int(image.size.width)
        let height = image.cgImage?.height ?? Int(image.size.height)
        let cost = max(1, width * height * 4)
        artworkCache.setObject(image, forKey: trackID as NSString, cost: cost)
    }

    func applyRemoteArtwork(_ image: UIImage, trackID: String) {
        guard metadata[trackID] != nil else { return }
        objectWillChange.send()
        cacheArtwork(image, trackID: trackID)
        if current?.id == trackID { updateNowPlaying() }
    }

    /// Đọc lại bìa cục bộ khi bộ nhớ đệm đã giải phóng ảnh.
    func ensureLocalArtwork(for track: Track) {
        guard localIndex.matches(track), artwork(for: track.id) == nil,
              localArtworkTasks[track.id] == nil else { return }
        let id = track.id
        let taskID = UUID()
        localArtworkTaskIDs[id] = taskID
        localArtworkTasks[id] = Task { [weak self] in
            defer {
                if self?.localArtworkTaskIDs[id] == taskID {
                    self?.localArtworkTasks.removeValue(forKey: id)
                    self?.localArtworkTaskIDs.removeValue(forKey: id)
                }
            }
            guard let self = self else { return }
            let overrideURL = self.coverOverrideURL(id)
            let saved = await Task.detached(priority: .utility) { try? BoundedFileReader.read(overrideURL, maximum: CoverOverrideStore.maximumOutputBytes) }.value
            guard !Task.isCancelled else { return }
            if let saved = saved, let image = UIImage(data: saved), self.localIndex.matches(track) {
                self.objectWillChange.send()
                self.cacheArtwork(image, trackID: id)
                if self.current?.id == id { self.updateNowPlaying() }
                return
            }
            // Một ảnh tùy chọn bị hỏng không được ngăn ảnh nhúng hiển thị.
            // Lưu/xóa ảnh mới hủy task này; kiểm tra hủy trước khi ghi cache.
            let asset = AVURLAsset(url: track.url)
            let items = (try? await asset.load(.commonMetadata)) ?? []
            guard !Task.isCancelled else { return }
            for item in items where item.commonKey == .commonKeyArtwork {
                guard let bytes = try? await item.load(.dataValue), bytes.count <= 8_000_000 else { continue }
                let thumbnail = await Task.detached(priority: .utility) { Self.thumbnailJPEG(bytes) }.value
                guard !Task.isCancelled, let thumbnail = thumbnail, let image = UIImage(data: thumbnail),
                      self.localIndex.matches(track) else { return }
                self.objectWillChange.send()
                self.cacheArtwork(image, trackID: id)
                if self.current?.id == id { self.updateNowPlaying() }
                return
            }
        }
    }

    private func nonEmpty(_ value: String?) -> String? {
        guard let clean = value?.trimmingCharacters(in: .whitespacesAndNewlines), !clean.isEmpty else { return nil }
        return clean
    }
    private func userOverride(for track: Track) -> TrackOverride? { track.stableID == nil ? trackOverrides[track.id] : nil }
    func effectiveArtist(_ track: Track) -> String? { nonEmpty(userOverride(for: track)?.artist) ?? nonEmpty(metadata[track.id]?.artist) }
    func effectiveAlbum(_ track: Track) -> String? { nonEmpty(userOverride(for: track)?.album) ?? nonEmpty(metadata[track.id]?.album) }
    func effectiveGenre(_ track: Track) -> String? { nonEmpty(userOverride(for: track)?.genre) ?? nonEmpty(metadata[track.id]?.genre) }
    func displayTitle(_ track: Track) -> String { nonEmpty(userOverride(for: track)?.title) ?? nonEmpty(metadata[track.id]?.title) ?? track.title }
    func displayArtist(_ track: Track) -> String { effectiveArtist(track) ?? "Nghệ sĩ không rõ" }
    func displayAlbum(_ track: Track) -> String { effectiveAlbum(track) ?? "Album không rõ" }
    func effectiveAlbumArtist(_ track: Track) -> String? { nonEmpty(userOverride(for: track)?.albumArtist) ?? nonEmpty(metadata[track.id]?.albumArtist) }
    func effectiveTrackNumber(_ track: Track) -> Int? { userOverride(for: track)?.trackNumber ?? metadata[track.id]?.trackNumber }
    func effectiveDiscNumber(_ track: Track) -> Int? { userOverride(for: track)?.discNumber ?? metadata[track.id]?.discNumber }
    func displayAlbumArtist(_ track: Track) -> String { effectiveAlbumArtist(track) ?? displayArtist(track) }

    @discardableResult
    func setTrackOverride(_ value: TrackOverride?, for track: Track) -> Bool {
        guard localIndex.matches(track),
              track.id.utf8.count <= 2_000, value?.isValid ?? true else { return false }
        var updated = trackOverrides
        if let value = value, value.hasValues { updated[track.id] = value } else { updated.removeValue(forKey: track.id) }
        guard updated.count <= 50_000, let data = try? JSONEncoder().encode(updated) else { return false }
        UserDefaults.standard.set(data, forKey: "onye.track.overrides")
        trackOverrides = updated
        if current?.id == track.id { refreshSleepFade(); updateNowPlaying() }
        return true
    }
    func setBatchOverrides(ids: [String], field: BatchOverrideField, operation: BatchOverrideOperation) -> BatchOverridePlan? {
        let available = localIndex.available
        guard let plan = BatchTrackOverrides.plan(existing: trackOverrides, candidates: ids, available: available,
                                                  field: field, operation: operation),
              let data = try? JSONEncoder().encode(plan.values) else { return nil }
        if plan.changed > 0 {
            let undo = BatchOverrideUndo.capture(ids: ids, before: trackOverrides, after: plan.values)
            UserDefaults.standard.set(data, forKey: "onye.track.overrides")
            trackOverrides = plan.values
            batchOverrideUndo = undo
            if let current = current, current.stableID == nil, ids.contains(current.id) { refreshSleepFade(); updateNowPlaying() }
        }
        return plan
    }

    func undoBatchOverrides() -> BatchOverrideUndoPlan? {
        guard let undo = batchOverrideUndo else { return nil }
        let available = localIndex.available
        let plan = undo.plan(current: trackOverrides, available: available)
        guard let data = try? JSONEncoder().encode(plan.values) else { return nil }
        if plan.restored > 0 {
            UserDefaults.standard.set(data, forKey: "onye.track.overrides")
            trackOverrides = plan.values
            if let current = current, current.stableID == nil { refreshSleepFade(); updateNowPlaying() }
        }
        batchOverrideUndo = nil
        return plan
    }

    @discardableResult
    private func updateRecentSearchTracks(_ updated: [String]) -> Bool {
        guard RecentSearchTracks.valid(updated) else { return false }
        if case .saved = recentSearchStorageState {
            if RecentSearchStorage.write(updated, expected: .saved(recentSearchTrackIDs), defaults: .standard) {
                recentSearchStorageState = .saved(updated)
            } else { recentSearchStorageState = .invalid; return false }
        }
        recentSearchTrackIDs = updated
        return true
    }

    func enableRecentSearchStorage() -> Bool {
        guard recentSearchStorageState == .session,
              RecentSearchStorage.write(recentSearchTrackIDs, expected: .session, defaults: .standard) else {
            recentSearchStorageState = .invalid; return false
        }
        recentSearchStorageState = .saved(recentSearchTrackIDs)
        return true
    }

    func disableRecentSearchStorage(expected: [String]) -> Bool {
        guard recentSearchStorageState == .saved(expected), recentSearchTrackIDs == expected,
              RecentSearchStorage.disable(expected: expected, defaults: .standard) else {
            recentSearchStorageState = .invalid; return false
        }
        recentSearchStorageState = .session
        return true
    }

    func resumeRecentSearchSessionIfAbsent() -> Bool {
        guard recentSearchStorageState == .invalid, RecentSearchStorage.read(.standard) == .session else { return false }
        recentSearchStorageState = .session
        return true
    }

    func discardInvalidRecentSearchStorage(_ snapshot: Data) -> Bool {
        guard recentSearchStorageState == .invalid,
              RecentSearchStorage.discardStored(snapshot, defaults: .standard) else { return false }
        recentSearchStorageState = .session
        return true
    }

    func rememberSearchTrack(_ track: Track, query: String) {
        guard localIndex.matches(track),
              let updated = RecentSearchTracks.record(track.id, query: query, isLocal: true,
                  available: [track.id], in: recentSearchTrackIDs) else { return }
        updateRecentSearchTracks(updated)
    }

    func removeRecentSearchTrack(_ id: String) -> Bool {
        updateRecentSearchTracks(recentSearchTrackIDs.filter { $0 != id })
    }

    func clearRecentSearchTracks(expected: [String]) -> Bool {
        guard let updated = RecentSearchTracks.clearing(expected: expected, current: recentSearchTrackIDs) else { return false }
        return updateRecentSearchTracks(updated)
    }

    @discardableResult
    private func updateRecentSearchGroups(_ updated: [RecentSearchGroup]) -> Bool {
        guard RecentSearchGroups.valid(updated) else { return false }
        if case .saved = recentSearchGroupStorageState {
            if RecentSearchGroupStorage.write(updated, expected: .saved(recentSearchGroups), defaults: .standard) {
                recentSearchGroupStorageState = .saved(updated)
            } else { recentSearchGroupStorageState = .invalid; return false }
        }
        recentSearchGroups = updated
        return true
    }

    func enableRecentSearchGroupStorage() -> Bool {
        guard recentSearchGroupStorageState == .session,
              RecentSearchGroupStorage.write(recentSearchGroups, expected: .session, defaults: .standard) else {
            recentSearchGroupStorageState = .invalid; return false
        }
        recentSearchGroupStorageState = .saved(recentSearchGroups)
        return true
    }

    func disableRecentSearchGroupStorage(expected: [RecentSearchGroup]) -> Bool {
        guard recentSearchGroupStorageState == .saved(expected), recentSearchGroups == expected,
              RecentSearchGroupStorage.disable(expected: expected, defaults: .standard) else {
            recentSearchGroupStorageState = .invalid; return false
        }
        recentSearchGroupStorageState = .session
        return true
    }

    func resumeRecentSearchGroupSessionIfAbsent() -> Bool {
        guard recentSearchGroupStorageState == .invalid, RecentSearchGroupStorage.read(.standard) == .session else { return false }
        recentSearchGroupStorageState = .session
        return true
    }

    func discardInvalidRecentSearchGroupStorage(_ snapshot: Data) -> Bool {
        guard recentSearchGroupStorageState == .invalid,
              RecentSearchGroupStorage.discardStored(snapshot, defaults: .standard) else { return false }
        recentSearchGroupStorageState = .session
        return true
    }

    func rememberSearchGroup(_ group: RecentSearchGroup, query: String) {
        let exists: Bool
        switch group {
        case .artist(let key): exists = localArtistGroups().contains { $0.id == key }
        case .album(let key): exists = localAlbumGroups().contains { $0.id == key }
        case .playlist(let id): exists = playlists.contains { $0.id == id }
        }
        guard exists, let updated = RecentSearchGroups.record(group, query: query, available: [group], existing: recentSearchGroups) else { return }
        updateRecentSearchGroups(updated)
    }

    func removeRecentSearchGroup(_ group: RecentSearchGroup) -> Bool {
        updateRecentSearchGroups(recentSearchGroups.filter { $0 != group })
    }

    func clearRecentSearchGroups(expected: [RecentSearchGroup]) -> Bool {
        guard let updated = RecentSearchGroups.clearing(expected: expected, current: recentSearchGroups) else { return false }
        return updateRecentSearchGroups(updated)
    }

    func openRecentSearchTrack(_ id: String) -> Bool {
        guard recentSearchTrackIDs.contains(id), let track = localIndex.unique[id],
              AudioLibraryScan.isAvailable(track.url, in: folder) else { return false }
        play(track, in: [track])
        return true
    }

    func filteredTracks(query: String, favoritesOnly: Bool, downloadedOnly: Bool, sort: LibrarySort,
                        listenFilter: LocalListenFilter = .all) -> [Track] {
        let key = LibraryFilterKey(query: query, favoritesOnly: favoritesOnly, downloadedOnly: downloadedOnly,
                                   sort: sort, localeIdentifier: Locale.current.identifier, listenFilter: listenFilter)
        if let cached = filteredCache.get(key) { return cached }
        let needle = LibrarySearch.normalized(query)
        let result = tracks.filter { track in
            (!favoritesOnly || favorites.contains(track.id)) &&
            (!downloadedOnly || isDownloadedTrack(track)) &&
            listenFilter.matches(count: localPlayCounts[track.id] ?? 0) &&
            LibrarySearch.matchesTrack(needle: needle, title: displayTitle(track), artist: displayArtist(track),
                                       album: displayAlbum(track), genre: effectiveGenre(track), filename: track.id)
        }.map { track in
            let sortKey = LibrarySortKey(id: track.id, filename: track.url.lastPathComponent, title: displayTitle(track), artist: effectiveArtist(track), album: effectiveAlbum(track), createdAt: track.fileCreatedAt, playCount: localPlayCounts[track.id] ?? 0, lastListenedAt: localLastListens[track.id])
            return (track: track, key: sortKey)
        }.sorted { LibrarySortRules.less($0.key, $1.key, by: sort) }.map { $0.track }
        filteredCache.store(result, for: key)
        return result
    }

    func localArtistGroups() -> [LocalArtistGroup] {
        let locale = Locale.current.identifier
        if let cached = artistCache.get(locale) { return cached }
        let sortedTracks = filteredTracks(query: "", favoritesOnly: false, downloadedOnly: false, sort: .title).filter { $0.stableID == nil }
        let grouped = Dictionary(grouping: sortedTracks) { ArtistRules.key(effectiveArtist($0)) }
        let result = grouped.keys.sorted(by: ArtistRules.less).map { LocalArtistGroup(id: $0, tracks: grouped[$0] ?? []) }
        artistCache.store(result, for: locale)
        return result
    }

    func localGenreGroups() -> [LocalGenreGroup] {
        let locale = Locale.current.identifier
        if let cached = genreCache.get(locale) { return cached }
        let sortedTracks = filteredTracks(query: "", favoritesOnly: false, downloadedOnly: false, sort: .title)
        let grouped = Dictionary(grouping: sortedTracks) { GenreRules.key(effectiveGenre($0)) }
        let result = grouped.keys.sorted(by: GenreRules.less).map { LocalGenreGroup(id: $0, tracks: grouped[$0] ?? []) }
        genreCache.store(result, for: locale)
        return result
    }

    func localAlbumGroups() -> [LocalAlbumGroup] {
        let locale = Locale.current.identifier
        if let cached = albumCache.get(locale) { return cached }
        let grouped = Dictionary(grouping: tracks.filter { $0.stableID == nil }) { track in
            return AlbumGrouping.key(album: effectiveAlbum(track), albumArtist: effectiveAlbumArtist(track), artist: effectiveArtist(track))
        }
        let result = grouped.keys.sorted(by: AlbumGrouping.less).map { key in
            LocalAlbumGroup(id: key, tracks: sortedAlbumTracks(grouped[key] ?? []))
        }
        albumCache.store(result, for: locale)
        return result
    }

    /// Sắp xếp tạm để duyệt/phát, không thay đổi thứ tự playlist trong bộ lưu.
    func sortedPlaylistView(_ tracks: [Track], order: PlaylistViewSort, reversed: Bool) -> [Track] {
        guard order != .custom else { return tracks }
        let keys = tracks.map { track in
            LibrarySortKey(id: track.id, filename: track.url.lastPathComponent, title: displayTitle(track),
                           artist: effectiveArtist(track), album: effectiveAlbum(track), createdAt: track.fileCreatedAt,
                           playCount: localPlayCounts[track.id] ?? 0, lastListenedAt: localLastListens[track.id])
        }
        let byID = Dictionary(tracks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let times: [String: Double]
        if order == .listeningTime, case .enabled(let events) = localListenEventsState {
            times = LocalTopListenEvents.measuredTotals(events, now: Date().timeIntervalSince1970) ?? [:]
        } else { times = [:] }
        return PlaylistViewSortRules.sorted(keys, order: order, reversed: reversed, listeningTimes: times).compactMap { byID[$0] }
    }

    func sortedAlbumTracks(_ values: [Track]) -> [Track] {
        values.sorted { left, right in
            let a = AlbumSortKey(disc: effectiveDiscNumber(left), track: effectiveTrackNumber(left), title: displayTitle(left))
            let b = AlbumSortKey(disc: effectiveDiscNumber(right), track: effectiveTrackNumber(right), title: displayTitle(right))
            if AlbumRules.less(a, b) { return true }
            if AlbumRules.less(b, a) { return false }
            return left.id < right.id
        }
    }

    private func publishMetadataBatch(_ batch: [String: TrackMetadata], expected: [String: Track]) {
        guard !batch.isEmpty else { return }
        let available = localIndex.available
        var merged = metadata
        for (id, var info) in batch where available.contains(id) && expected[id].map({ localIndex.matches($0) }) == true {
            if let image = info.artwork, !FileManager.default.fileExists(atPath: coverOverrideURL(id).path) { cacheArtwork(image, trackID: id) }
            // Không giữ ảnh vô hạn trong dictionary metadata.
            info.artwork = nil
            merged[id] = info
        }
        metadata = merged
        if let currentID = current?.id, batch[currentID] != nil { refreshSleepFade(); updateNowPlaying() }
    }

    /// Hủy công việc đọc cũ và xóa cache metadata của các tệp được chọn; không thay đổi override.
    func refreshLocalMetadata(ids: [String]) -> MetadataRefreshPlan {
        let available = localIndex.available
        let plan = MetadataBatchPolicy.refreshPlan(candidates: ids, available: available)
        guard !plan.ids.isEmpty else { return plan }
        metadataTask?.cancel()
        var updated = metadata
        for id in plan.ids {
            updated.removeValue(forKey: id)
            localArtworkTasks[id]?.cancel()
            localArtworkTasks.removeValue(forKey: id)
            localArtworkTaskIDs.removeValue(forKey: id)
            // Không xóa ảnh tùy chỉnh đã lưu hoặc cache của nó.
            if !FileManager.default.fileExists(atPath: coverOverrideURL(id).path) {
                artworkCache.removeObject(forKey: id as NSString)
            }
        }
        metadata = updated
        if let track = current, plan.ids.contains(track.id), track.stableID == nil {
            refreshSleepFade()
            ensureLocalArtwork(for: track)
            updateNowPlaying()
        }
        loadMetadata()
        return plan
    }

    private func loadMetadata() {
        metadataTask?.cancel()
        let pending = tracks.filter { localIndex.matches($0) && metadata[$0.id] == nil }
        let expected = Dictionary(uniqueKeysWithValues: pending.map { ($0.id, $0) })
        let savedInfo = offlineInfo
        metadataTask = Task { [weak self] in
            var batch: [String: TrackMetadata] = [:]
            var lastFlush = Date()
            for track in pending {
                guard !Task.isCancelled else { return }
                let asset = AVURLAsset(url: track.url)
                let items = (try? await asset.load(.commonMetadata)) ?? []
                let fallback = savedInfo[track.id]
                var found = TrackMetadata(title: fallback?.title, artist: fallback?.artist, album: fallback?.album, artwork: nil, genre: fallback?.genre)
                for item in items {
                    guard let key = item.commonKey?.rawValue else { continue }
                    switch key {
                    case AVMetadataKey.commonKeyTitle.rawValue:
                        if let text = try? await item.load(.stringValue), !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { found.title = text }
                    case AVMetadataKey.commonKeyArtist.rawValue:
                        if let text = try? await item.load(.stringValue), !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { found.artist = text }
                    case AVMetadataKey.commonKeyAlbumName.rawValue:
                        if let text = try? await item.load(.stringValue), !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { found.album = text }
                    case AVMetadataKey.commonKeyArtwork.rawValue:
                        if let data = try? await item.load(.dataValue), data.count <= 8_000_000 {
                            let thumbnail = await Task.detached(priority: .utility) { Self.thumbnailJPEG(data) }.value
                            if !Task.isCancelled, let thumbnail = thumbnail { found.artwork = UIImage(data: thumbnail) }
                        }
                    default: break
                    }
                }
                // Common metadata có thể không chứa album artist / số track; đọc thêm các tag định dạng.
                let formats = (try? await asset.load(.availableMetadataFormats)) ?? []
                for format in formats.prefix(8) {
                    guard !Task.isCancelled else { return }
                    let tagged = (try? await asset.loadMetadata(for: format)) ?? []
                    for item in tagged {
                        let tag = item.identifier?.rawValue.lowercased() ?? ""
                        let isAlbumArtist = tag.hasSuffix("/aart") || tag.hasSuffix("/tpe2") || tag.hasSuffix("/albumartist")
                        let isTrack = tag.hasSuffix("/trkn") || tag.hasSuffix("/trck") || tag.hasSuffix("/tracknumber")
                        let isDisc = tag.hasSuffix("/disk") || tag.hasSuffix("/tpos") || tag.hasSuffix("/discnumber")
                        let isGenre = GenreRules.isGenreTag(tag)
                        let isGain = tag.hasSuffix("/replaygain_track_gain") || tag.hasSuffix("/replaygain_track_peak") || tag.hasSuffix("/replaygain_album_gain") || tag.hasSuffix("/replaygain_album_peak")
                        guard isAlbumArtist || isTrack || isDisc || isGenre || isGain else { continue }
                        let text = (try? await item.load(.stringValue))?.trimmingCharacters(in: .whitespacesAndNewlines)
                        if isAlbumArtist, let text = text, !text.isEmpty { found.albumArtist = text }
                        if isTrack, let text = text, let number = AlbumRules.number(from: text) { found.trackNumber = number }
                        if isDisc, let text = text, let number = AlbumRules.number(from: text) { found.discNumber = number }
                        if isGenre, let text = text, !text.isEmpty { found.genre = text }
                        if isGain, let text = text { found.replayGain.accept(identifier: tag, value: text) }
                    }
                }
                guard !Task.isCancelled, let self = self else { return }
                batch[track.id] = found
                let containsPlayingTrack = self.current.map { batch[$0.id] != nil } ?? false
                if MetadataBatchPolicy.shouldFlush(count: batch.count, elapsed: Date().timeIntervalSince(lastFlush), containsPlayingTrack: containsPlayingTrack) {
                    self.publishMetadataBatch(batch, expected: expected)
                    batch.removeAll(keepingCapacity: true)
                    lastFlush = Date()
                }
            }
            guard !Task.isCancelled, let self = self else { return }
            self.publishMetadataBatch(batch, expected: expected)
        }
    }

    private func finishImport(_ report: AudioImportReport) {
        isImporting = false
        importStatus = ""
        activeImportID = nil
        importCancellation = nil
        reload()
        var summary = report.cancelled ? "Đã dừng nhập. " : ""
        summary += "Đã thêm \(report.imported) bài."
        if report.skipped > 0 { summary += " Bỏ qua \(report.skipped) tệp trùng tên hoặc tên không hợp lệ." }
        if report.unsupported > 0 { summary += " Bỏ qua \(report.unsupported) tệp có đuôi hoặc URL không được hỗ trợ." }
        if report.renamed > 0 { summary += " Đổi tên \(report.renamed) tệp trùng." }
        var lyricsAdded = 0, lyricsExisting = 0
        for (filename, text) in report.sidecarLyrics {
            let key = "onye.lrc." + Data(filename.utf8).base64EncodedString()
            if UserDefaults.standard.object(forKey: key) == nil {
                UserDefaults.standard.set(text, forKey: key)
                lyricsAdded += 1
            } else { lyricsExisting += 1 }
        }
        if lyricsAdded > 0 || lyricsExisting > 0 || report.sidecarFailures > 0 || report.sidecarAmbiguous > 0 {
            summary += "\nLời đi kèm: thêm \(lyricsAdded), đã có \(lyricsExisting), không ghép do mơ hồ \(report.sidecarAmbiguous), lỗi \(report.sidecarFailures)."
        }
        if let warning = report.sidecarWarning { summary += "\n" + warning }
        if let warning = report.scanWarning { summary += "\n" + warning }
        if report.failureCount > 0 {
            summary += "\nKhông nhập được \(report.failureCount) tệp:\n" + report.failures.joined(separator: "\n")
            if report.failureCount > report.failures.count { summary += "\n…và \(report.failureCount - report.failures.count) tệp khác." }
        }
        importSummary = summary
    }

    func cancelImport() {
        guard let cancellation = importCancellation else { return }
        cancellation.cancel()
        importStatus = "Đang dừng nhập…"
    }

    private func updateImportProgress(_ id: UUID, completed: Int, total: Int) {
        guard activeImportID == id, importCancellation?.isCancelled == false else { return }
        importStatus = "Đã xử lý \(completed)/\(total) tệp"
    }

    func receiveOpenedAudio(_ url: URL) {
        guard OpenAudioPolicy.accepts(url) else {
            errorMessage = "Chỉ nhận tệp âm thanh cục bộ có định dạng được hỗ trợ."
            return
        }
        guard !isImporting else {
            errorMessage = "Đang nhập nhạc; hãy gửi lại tệp sau khi hoàn tất."
            return
        }
        // Giữ quyền truy cập từ thời điểm nhận URL đến khi kết thúc sao chép.
        let scoped = url.startAccessingSecurityScopedResource()
        importFiles([url], renameDuplicates: UserDefaults.standard.bool(forKey: "onye.import.renameDuplicates")) {
            if scoped { url.stopAccessingSecurityScopedResource() }
        }
    }

    func importFiles(_ urls: [URL], renameDuplicates: Bool = false, onFinished: (() -> Void)? = nil) {
        guard !urls.isEmpty else { onFinished?(); return }
        guard LibraryOperationPolicy.canBeginImport(isImporting: isImporting, isDownloading: isDownloading, isBulkDownloading: isBulkDownloading) else {
            errorMessage = "Đang nhập hoặc tải nhạc; hãy thử lại khi hoàn tất."
            onFinished?()
            return
        }
        isImporting = true
        importStatus = "Đang chuẩn bị nhập…"
        let destination = folder
        let id = UUID()
        let cancellation = ImportCancellation()
        activeImportID = id
        importCancellation = cancellation
        Task { [weak self] in
            let report = await Task.detached(priority: .userInitiated) { [weak self] in
                AudioImportWorker.copyFiles(urls, destination: destination, renameDuplicates: renameDuplicates,
                                            cancellation: cancellation) { completed, total in
                    Task { @MainActor in self?.updateImportProgress(id, completed: completed, total: total) }
                }
            }.value
            self?.finishImport(report)
            onFinished?()
        }
    }

    func importFolder(_ source: URL, renameDuplicates: Bool = false, includeLyrics: Bool = false) {
        guard LibraryOperationPolicy.canBeginImport(isImporting: isImporting, isDownloading: isDownloading, isBulkDownloading: isBulkDownloading) else {
            errorMessage = "Đang nhập hoặc tải nhạc; hãy thử lại khi hoàn tất."
            return
        }
        isImporting = true
        importStatus = "Đang quét thư mục…"
        let destination = folder
        let id = UUID()
        let cancellation = ImportCancellation()
        activeImportID = id
        importCancellation = cancellation
        Task { [weak self] in
            let report = await Task.detached(priority: .userInitiated) { [weak self] () -> AudioImportReport in
                let permitted = source.startAccessingSecurityScopedResource()
                defer { if permitted { source.stopAccessingSecurityScopedResource() } }
                let scan = AudioImportWorker.scanFolder(source, cancellation: cancellation, collectSidecars: includeLyrics)
                var report = AudioImportWorker.copyFiles(scan.files, destination: destination, renameDuplicates: renameDuplicates,
                                                         cancellation: cancellation) { completed, total in
                    Task { @MainActor in self?.updateImportProgress(id, completed: completed, total: total) }
                }
                report.cancelled = report.cancelled || scan.cancelled
                if includeLyrics && !report.cancelled {
                    Task { @MainActor in
                        guard let self = self, self.activeImportID == id, !cancellation.isCancelled else { return }
                        self.importStatus = "Đang kiểm tra lời LRC/TXT đi kèm…"
                    }
                    FolderLyricsImport.collect(scan: scan, report: &report, cancellation: cancellation)
                }
                if scan.truncated || scan.inaccessible > 0 {
                    report.scanWarning = "Quét chưa đầy đủ: \(scan.inaccessible) mục không truy cập được" + (scan.truncated ? "; đã đạt giới hạn quét." : ".")
                }
                return report
            }.value
            self?.finishImport(report)
        }
    }

    enum OfflineDownloadError: Error {
        case invalidSource, invalidResponse, unsupportedType, tooLarge, alreadyDownloaded, wifiRequired
        case quotaExceeded, quotaUnavailable, storageChanged, busy
    }

    /// Chỉ nhận diện bản tải có metadata do Onye lưu, không suy đoán từ tên tệp.
    func isDownloadedTrack(_ track: Track) -> Bool {
        track.url.isFileURL && offlineInfo[track.id] != nil
    }

    func hasOfflineCopy(sourceKey: String?) -> Bool {
        guard let sourceKey = sourceKey else { return false }
        let available = Set(tracks.map(\.id))
        return offlineInfo.contains { available.contains($0.key) && $0.value.sourceKey == sourceKey }
    }

    func beginBulkDownload() -> Bool {
        guard LibraryOperationPolicy.canBeginBulk(isImporting: isImporting, isDownloading: isDownloading, isBulkDownloading: isBulkDownloading) else { return false }
        isBulkDownloading = true
        return true
    }

    func endBulkDownload() { isBulkDownloading = false }

    func setDownloadQuota(_ value: Int) {
        guard !isDownloading, !isBulkDownloading, DownloadQuota.valid(value) else { return }
        downloadQuotaGiB = value
        UserDefaults.standard.set(value, forKey: "onye.download.quotaGiB")
    }

    private func recognizedDownloadURLs() -> [URL] {
        tracks.filter { isDownloadedTrack($0) }.map(\.url).sorted { $0.path < $1.path }
    }

    /// Quét ngoài main actor, từ chối nếu không đọc được size hoặc danh sách đổi trong khi quét.
    private func remainingDownloadBudget() async throws -> Int64? {
        let quota = downloadQuotaGiB
        guard quota > 0 else { return nil }
        let urls = recognizedDownloadURLs()
        let sizes = await Task.detached(priority: .utility) { () -> [Int64?] in
            urls.map { url in
                guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                      values.isRegularFile == true, let size = values.fileSize, size >= 0 else { return nil }
                return Int64(size)
            }
        }.value
        if downloadCancelRequested { throw BoundedDownload.Failure.cancelled }
        guard quota == downloadQuotaGiB, urls == recognizedDownloadURLs() else { throw OfflineDownloadError.storageChanged }
        guard let remaining = DownloadQuota.remaining(gibibytes: quota, sizes: sizes) else { throw OfflineDownloadError.quotaUnavailable }
        return remaining
    }

    /// Chỉ gọi sau thao tác tải của người dùng. Không lưu URL chứa token vào ổ đĩa.
    func downloadRemoteTrack(_ track: Track, info: OfflineTrackInfo, original: Bool = false) async throws {
        guard track.stableID?.hasPrefix("subsonic:") == true, track.url.scheme?.lowercased() == "https" else {
            throw OfflineDownloadError.invalidSource
        }
        if hasOfflineCopy(sourceKey: info.sourceKey) { throw OfflineDownloadError.alreadyDownloaded }
        guard offlineInfo.count < 50_000, (info.sourceKey?.utf8.count ?? 0) <= OfflineMetadataPolicy.maximumBytes else {
            throw OfflineDownloadError.invalidResponse
        }
        let safeInfo = OfflineMetadataPolicy.sanitize(info)
        guard let downloadURL = original ? track.originalDownloadURL : track.url,
              downloadURL.scheme?.lowercased() == "https" else { throw OfflineDownloadError.invalidSource }
        guard LibraryOperationPolicy.canBeginDownload(isImporting: isImporting, isDownloading: isDownloading) else { throw OfflineDownloadError.busy }
        guard !wifiOnlyDownloads || network.permitsWifiOnlyDownload else { throw OfflineDownloadError.wifiRequired }
        downloadInterruptedByNetwork = false
        downloadCancelRequested = false
        isDownloading = true
        downloadProgress = nil
        let downloadID = UUID()
        activeDownloadID = downloadID
        defer { activeDownload = nil; activeDownloadID = nil; isDownloading = false; downloadProgress = nil }
        let budget = try await remainingDownloadBudget()
        if downloadCancelRequested { throw BoundedDownload.Failure.cancelled }
        guard !wifiOnlyDownloads || network.permitsWifiOnlyDownload else { throw OfflineDownloadError.wifiRequired }
        if let budget = budget, budget <= 0 { throw OfflineDownloadError.quotaExceeded }
        let maximum = min(Int64(500_000_000), budget ?? 500_000_000)
        let transfer = BoundedDownload(maximum: maximum, wifiOnly: wifiOnlyDownloads) { [weak self] completed, expected in
            Task { @MainActor in
                guard let self = self, self.isDownloading, self.activeDownloadID == downloadID else { return }
                self.downloadProgress = expected > 0 ? min(1, Double(completed) / Double(expected)) : nil
            }
        }
        activeDownload = transfer
        let result: (URL, HTTPURLResponse)
        do { result = try await transfer.start(url: downloadURL) }
        catch {
            if downloadInterruptedByNetwork { throw OfflineDownloadError.wifiRequired }
            if let failure = error as? BoundedDownload.Failure, case .tooLarge = failure, maximum < 500_000_000 { throw OfflineDownloadError.quotaExceeded }
            throw error
        }
        let (temporary, http) = result
        defer { try? FileManager.default.removeItem(at: temporary) }
        guard !downloadInterruptedByNetwork else { throw OfflineDownloadError.wifiRequired }
        let fileValues = try temporary.resourceValues(forKeys: [.fileSizeKey])
        guard let size = fileValues.fileSize, size > 0, size <= 500_000_000 else { throw OfflineDownloadError.tooLarge }
        let finalBudget = try await remainingDownloadBudget()
        guard !downloadCancelRequested else { throw BoundedDownload.Failure.cancelled }
        guard !downloadInterruptedByNetwork, !wifiOnlyDownloads || network.permitsWifiOnlyDownload else { throw OfflineDownloadError.wifiRequired }
        if let finalBudget = finalBudget, Int64(size) > finalBudget { throw OfflineDownloadError.quotaExceeded }
        if hasOfflineCopy(sourceKey: info.sourceKey) { throw OfflineDownloadError.alreadyDownloaded }
        guard offlineInfo.count < 50_000 else { throw OfflineDownloadError.invalidResponse }
        guard let ext = DownloadFormatPolicy.fileExtension(mime: http.mimeType, originalExtension: track.originalExtension,
                                                           allowFallback: original) else {
            throw OfflineDownloadError.unsupportedType
        }
        guard let filename = DownloadFilenamePolicy.make(title: safeInfo.title, fileExtension: ext, identifier: UUID()) else {
            throw OfflineDownloadError.unsupportedType
        }
        try Task.checkCancellation()
        let file = folder.appendingPathComponent(filename)
        try FileManager.default.moveItem(at: temporary, to: file)
        offlineInfo[file.lastPathComponent] = safeInfo
        if let encoded = try? JSONEncoder().encode(offlineInfo) { UserDefaults.standard.set(encoded, forKey: "onye.offline.info") }
        reload()
    }

    func cancelOfflineDownload() { downloadCancelRequested = true; activeDownload?.cancel() }

    func play(_ track: Track, in tracks: [Track]? = nil) {
        guard track.stableID != nil || localIndex.matches(track) else {
            errorMessage = "Bài không còn khả dụng hoặc trùng định danh. Hãy làm mới thư viện."
            return
        }
        let input = tracks ?? self.tracks
        let collection = localIndex.playable(input)
        startCollection(track, collection: collection, skipped: input.count - collection.count, shuffled: nil)
    }

    private func startCollection(_ track: Track, collection: [Track], skipped: Int, shuffled: Bool?) {
        guard let plan = QueueRules.initialQueue(collection.map(\.id), current: track.id) else {
            errorMessage = "Không thể tạo hàng đợi cho bài này."
            return
        }
        var available: [String: Track] = [:]
        let selectedIDs = Set(plan.ids)
        for item in collection where selectedIDs.contains(item.id) && available[item.id] == nil { available[item.id] = item }
        // Ưu tiên đối tượng được chọn khi các mục có cùng ID nhưng thông tin khác nhau.
        available[track.id] = track
        if let shuffled = shuffled { shuffle = shuffled }
        queue = plan.ids.compactMap { available[$0] }
        if plan.omitted > 0 || plan.duplicates > 0 || plan.invalid > 0 || skipped > 0 {
            errorMessage = "Hàng đợi giữ tối đa 50.000 ID khác nhau: bỏ qua \(plan.duplicates) mục trùng, \(plan.invalid + skipped) mục không khả dụng và \(plan.omitted) mục vượt giới hạn. Bài được chọn vẫn được giữ."
        }
        shuffleNavigator.reset(queue: queue.map(\.id), current: track.id)
        start(track)
    }

    func openServerQueueAtSavedPosition(_ collection: [Track], index: Int, seconds: Double) -> Bool {
        guard !collection.isEmpty, collection.count <= 10_000, collection.indices.contains(index),
              LocalBookmarks.isPositionValid(seconds), Set(collection.map(\.id)).count == collection.count,
              collection.allSatisfy({ $0.stableID?.hasPrefix("subsonic:") == true && $0.url.scheme?.lowercased() == "https" && $0.url.host != nil }) else { return false }
        let selected = collection[index]
        queue = collection
        shuffle = false
        shuffleNavigator.reset(queue: collection.map(\.id), current: selected.id)
        start(selected, autoplay: false)
        // Phiên cục bộ cũ không mô tả hàng đợi server hiện tại.
        saveSession()
        requestRestorationSeek(seconds)
        return true
    }

    func openPodcastAtSavedPosition(_ track: Track, seconds: Double) -> Bool {
        guard let id = track.stableID, PodcastProgress.validID(id), LocalBookmarks.isPositionValid(seconds), seconds > 0 else { return false }
        queue = [track]
        shuffleNavigator.reset(queue: [track.id], current: track.id)
        start(track, autoplay: false)
        requestRestorationSeek(seconds)
        return true
    }

    /// Bắt đầu từ danh sách đang xem; không sửa nội dung playlist/thư viện.
    func playCollection(_ collection: [Track], shuffled: Bool) {
        let playable = localIndex.playable(collection)
        guard let first = shuffled ? playable.randomElement() : playable.first else {
            errorMessage = "Không có bài khả dụng. Hãy kiểm tra thư viện."
            return
        }
        startCollection(first, collection: playable, skipped: collection.count - playable.count, shuffled: shuffled)
    }

    private func start(_ track: Track, autoplay: Bool = true, preserveListeningProgress: Bool = false) {
        flushListenEventDuration(force: true)
        if !preserveListeningProgress || current?.id != track.id { activeListenEventID = nil }
        savePodcastProgress()
        seekTimeoutTask?.cancel()
        seekTimeoutTask = nil
        restorationSeekID = nil
        bookmarkSeekID = nil
        resumeAfterSeek = false
        if !preserveListeningProgress || current?.id != track.id { clearABRepeat() }
        abSeekID = nil
        interruptionState.invalidateResume()
        if preserveListeningProgress, current?.id == track.id {
            scrobbleProgress.interrupt()
            localListenProgress.interrupt()
        } else {
            scrobbleProgress = ScrobbleProgress()
            localListenProgress = ScrobbleProgress()
        }
        if let observer = endObserver { NotificationCenter.default.removeObserver(observer); endObserver = nil }
        if let observer = playbackFailureObserver { NotificationCenter.default.removeObserver(observer); playbackFailureObserver = nil }
        playerTimeControlObserver?.invalidate()
        playerTimeControlObserver = nil
        itemStatusObserver?.invalidate()
        itemStatusObserver = nil
        if let observer = timeObserver, let oldPlayer = player { oldPlayer.removeTimeObserver(observer); timeObserver = nil }
        // Không để player trước tiếp tục phát khi thay item hoặc mở dấu ở trạng thái tạm dừng.
        player?.pause()
        position = 0
        duration = 0
        isBuffering = false
        canRetryPlayback = false
        var canAutoplay = autoplay
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            if autoplay {
                try AVAudioSession.sharedInstance().setActive(true)
                interruptionState.reset()
            }
        } catch {
            canAutoplay = false
            errorMessage = "Không thể kích hoạt âm thanh. Bài đã mở tạm dừng; hãy thử phát lại."
        }
        let item = AVPlayerItem(url: track.url)
        if track.url.isFileURL, let processor = audioLabProcessor {
            Task { [weak self, weak item] in
                guard let item = item else { return }
                let mix = await AudioLabTapBuilder.makeAudioMix(for: item.asset, processor: processor)
                guard let self = self, self.player?.currentItem === item, let mix = mix else { return }
                item.audioMix = mix
            }
        }
        originalPitchAlgorithm = item.audioTimePitchAlgorithm
        if let algorithm = playbackPitchMode.algorithm { item.audioTimePitchAlgorithm = algorithm }
        // Áp đúng bài mới trước khi player bắt đầu; giữ bản gain server ổn định trong phiên phát.
        current = track
        activeServerReplayGain = metadata[track.id]?.replayGain ?? ReplayGainTags()
        if track.stableID == nil { captureLocalReplayGain(track) }
        let newPlayer = AVPlayer(playerItem: item)
        newPlayer.defaultRate = playbackRate
        player = newPlayer
        refreshSleepFade()
        playerTimeControlObserver = newPlayer.observe(\.timeControlStatus, options: [.initial, .new]) { [weak self, weak newPlayer] _, _ in
            Task { @MainActor in
                guard let self = self, let observed = newPlayer, self.player === observed else { return }
                self.refreshBuffering()
            }
        }
        itemStatusObserver = item.observe(\.status, options: [.initial, .new]) { [weak self, weak item] observed, _ in
            guard observed.status == .failed else { return }
            let reason = observed.error?.localizedDescription ?? "Không thể đọc tệp âm thanh."
            Task { @MainActor in
                guard let self = self, let item = item, self.player?.currentItem === item else { return }
                // Lỗi mạng có thể chứa URL kèm token của máy chủ; không hiện chi tiết đó.
                let message = track.stableID != nil || !track.url.isFileURL
                    ? "Không phát được từ nguồn mạng. Kiểm tra kết nối và quyền truy cập."
                    : "Không phát được bài hát: " + reason
                self.markPlaybackFailure(message)
            }
        }
        timeObserver = newPlayer.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.5, preferredTimescale: 600), queue: .main) { [weak self, weak item, weak newPlayer] _ in
            Task { @MainActor in
                guard let self = self, let item = item, let observedPlayer = newPlayer,
                      self.player === observedPlayer, observedPlayer.currentItem === item else { return }
                self.enforceSleepDeadline()
                // Đọc lại vị trí hiện tại thay vì dùng giá trị callback cũ có thể đến sau một lần tua.
                let seconds = observedPlayer.currentTime().seconds
                let length = item.duration.seconds
                if self.restorationSeekID == nil { self.position = seconds.isFinite ? max(0, seconds) : 0 }
                self.duration = length.isFinite ? max(0, length) : 0
                self.refreshSleepFade()
                if self.duration > 0, let range = self.abRange, !range.isCompatible(with: self.duration) {
                    self.clearABRepeat()
                    self.errorMessage = "Thời lượng bài đã thay đổi; đoạn A–B không còn hợp lệ và đã được tắt."
                }
                if PlaybackStateRules.canCapturePosition(restorationPending: self.restorationSeekID != nil, bookmarkPending: self.bookmarkSeekID != nil, loopPending: self.abSeekID != nil), let current = self.current, current.stableID == nil {
                    let event = self.localListenProgress.tick(now: ProcessInfo.processInfo.systemUptime,
                        playing: self.isPlaying && observedPlayer.timeControlStatus == .playing, duration: self.duration)
                    if event.submit { self.recordLocalListen(current) }
                    self.flushListenEventDuration()
                }
                if PlaybackStateRules.canCapturePosition(restorationPending: self.restorationSeekID != nil, bookmarkPending: self.bookmarkSeekID != nil, loopPending: self.abSeekID != nil), self.scrobbleEnabled, let current = self.current, current.scrobbleURL != nil {
                    let events = self.scrobbleProgress.tick(now: ProcessInfo.processInfo.systemUptime,
                        playing: self.isPlaying && observedPlayer.timeControlStatus == .playing, duration: self.duration)
                    if events.nowPlaying { self.reportListening(current.nowPlayingURL) }
                    if events.submit { self.reportListening(current.scrobbleURL) }
                }
                // Ghi khoảng thời gian vừa nghe trước khi ngắt tiến độ để tua A–B.
                if self.restorationSeekID == nil, let range = self.abRange, range.shouldLoop(position: self.position, playing: self.isPlaying && observedPlayer.timeControlStatus == .playing) {
                    self.loopAB(on: observedPlayer, item: item)
                }
                let second = Int(min(self.position, Double(Int32.max)))
                if second != self.lastNowPlayingSecond {
                    self.lastNowPlayingSecond = second
                    self.updateNowPlaying()
                }
                if self.isPlaying && PlaybackStateRules.canCapturePosition(restorationPending: self.restorationSeekID != nil, bookmarkPending: self.bookmarkSeekID != nil, loopPending: self.abSeekID != nil) && second / 5 != self.lastSavedSecond / 5 {
                    self.lastSavedSecond = second
                    self.saveSession()
                }
            }
        }
        endObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { [weak self, weak item, weak newPlayer] _ in
            Task { @MainActor in
                guard let self = self, let item = item, let observedPlayer = newPlayer,
                      self.player === observedPlayer, observedPlayer.currentItem === item else { return }
                self.trackFinished()
            }
        }
        playbackFailureObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemFailedToPlayToEndTime, object: item, queue: .main) { [weak self, weak item] _ in
            Task { @MainActor in
                guard let self = self, let item = item, self.player?.currentItem === item else { return }
                self.markPlaybackFailure("Bài hát bị gián đoạn. Kiểm tra tệp hoặc kết nối rồi thử lại.")
            }
        }
        refreshSleepFade()
        if track.stableID == nil { ensureLocalArtwork(for: track) }
        else { loadRemoteArtwork(for: track) }
        if canAutoplay {
            player?.play()
            rememberPlay(track)
        }
        isPlaying = canAutoplay
        refreshBuffering()
        lastNowPlayingSecond = -1
        lastSavedSecond = -1
        updateNowPlaying()
        if canAutoplay { saveSession() }
    }

    private func markPlaybackFailure(_ message: String) {
        flushListenEventDuration(force: true)
        interruptionState.invalidateResume()
        // Không giữ vị trí tua dự kiến khi lỗi xảy ra trước callback seek.
        seekTimeoutTask?.cancel()
        seekTimeoutTask = nil
        restorationSeekID = nil
        bookmarkSeekID = nil
        resumeAfterSeek = false
        abSeekID = nil
        scrobbleProgress.interrupt()
        localListenProgress.interrupt()
        player?.pause()
        position = PlaybackStateRules.observedPosition(player?.currentTime().seconds)
        isPlaying = false
        isBuffering = false
        canRetryPlayback = true
        refreshSleepFade()
        updateNowPlaying()
        saveSession()
        errorMessage = message
    }

    func setPlaybackPitchMode(_ mode: PlaybackPitchMode) {
        playbackPitchMode = mode
        UserDefaults.standard.set(mode.rawValue, forKey: "onye.pitchMode")
        if let item = player?.currentItem, let algorithm = mode.algorithm ?? originalPitchAlgorithm {
            item.audioTimePitchAlgorithm = algorithm
        }
    }

    func setPlaybackRate(_ value: Float) {
        guard PlaybackSpeed.valid(value) else { return }
        playbackRate = value
        UserDefaults.standard.set(value, forKey: "onye.playbackRate")
        player?.defaultRate = value
        if isPlaying && !resumeAfterSeek { player?.rate = value }
        updateNowPlaying()
    }

    private func refreshBuffering() {
        isBuffering = PlaybackStateRules.showBuffering(requestedPlayback: isPlaying,
            waitingForData: resumeAfterSeek || player?.timeControlStatus == .waitingToPlayAtSpecifiedRate)
    }

    /// Giữ vị trí dự kiến khi AVPlayer đang tua; bỏ qua callback của player cũ hoặc lệnh đã bị thay thế.
    private func requestRestorationSeek(_ seconds: Double, userInitiated: Bool = false) {
        guard let player = player, let item = player.currentItem else { return }
        let target = PlaybackStateRules.restorationTarget(seconds, duration: duration)
        let token = UUID()
        seekTimeoutTask?.cancel()
        restorationSeekID = token
        bookmarkSeekID = nil
        abSeekID = nil
        scrobbleProgress.interrupt()
        localListenProgress.interrupt()
        position = target
        updateNowPlaying()
        player.seek(to: CMTime(seconds: target, preferredTimescale: 600)) { [weak self, weak player, weak item] finished in
            Task { @MainActor in
                guard let self = self, let player = player, let item = item,
                      self.player === player, player.currentItem === item, self.restorationSeekID == token else { return }
                self.restorationSeekID = nil
                self.seekTimeoutTask?.cancel()
                self.seekTimeoutTask = nil
                let shouldResume = PlaybackStateRules.resumeAfterSeek(waiting: self.resumeAfterSeek, requested: self.isPlaying, finished: finished)
                let deferred = self.resumeAfterSeek
                self.resumeAfterSeek = false
                let actual = player.currentTime().seconds
                self.position = PlaybackStateRules.observedPosition(actual)
                if shouldResume {
                    player.play()
                    if let current = self.current { self.rememberPlay(current) }
                } else if deferred && !finished {
                    player.pause()
                    self.isPlaying = false
                }
                self.refreshSleepFade()
                self.refreshBuffering()
                self.updateNowPlaying()
                // Kể cả seek thất bại cũng lưu vị trí thực thay vì vị trí dự kiến.
                self.saveSession()
                if !finished {
                    self.interruptionState.invalidateResume()
                    self.errorMessage = userInitiated ? "Không thể tua đến vị trí đã chọn." : "Không thể khôi phục vị trí phát; hãy kiểm tra và tua lại."
                } else if LocalBookmarks.seekIsApproximate(requested: target, actual: actual) {
                    self.errorMessage = "Vị trí thực tế lệch hơn 2 giây; tệp hoặc luồng có thể chỉ hỗ trợ tua xấp xỉ."
                }
            }
        }
        // Timer có thể bị trì hoãn khi app ở nền, nhưng không giữ chờ vô hạn khi callback không tới.
        seekTimeoutTask = Task { @MainActor [weak self, weak player, weak item] in
            do { try await Task.sleep(nanoseconds: 15_000_000_000) } catch { return }
            guard let self = self, let player = player, let item = item,
                  self.player === player, player.currentItem === item, self.restorationSeekID == token else { return }
            self.restorationSeekID = nil
            self.seekTimeoutTask = nil
            self.interruptionState.invalidateResume()
            let deferred = self.resumeAfterSeek
            self.resumeAfterSeek = false
            item.cancelPendingSeeks()
            if deferred { player.pause(); self.isPlaying = false }
            self.position = PlaybackStateRules.observedPosition(player.currentTime().seconds)
            self.refreshSleepFade()
            self.refreshBuffering()
            self.updateNowPlaying()
            self.saveSession()
            self.errorMessage = "Tua mất quá nhiều thời gian và đã bị hủy. Vị trí thực có thể không chính xác; hãy thử lại."
        }
    }

    /// Hết thời gian chỉ tác động lệnh và player còn khớp; callback tới muộn sẽ bị bỏ qua.
    private func armAuxiliarySeekTimeout(_ kind: AuxiliarySeekKind, token: UUID, player: AVPlayer, item: AVPlayerItem) {
        seekTimeoutTask?.cancel()
        seekTimeoutTask = Task { @MainActor [weak self, weak player, weak item] in
            do { try await Task.sleep(nanoseconds: 15_000_000_000) } catch { return }
            guard let self = self, let player = player, let item = item,
                  self.player === player, player.currentItem === item,
                  PlaybackStateRules.matchesAuxiliarySeek(kind, token: token, bookmark: self.bookmarkSeekID, loop: self.abSeekID) else { return }
            self.bookmarkSeekID = nil
            self.abSeekID = nil
            self.seekTimeoutTask = nil
            self.interruptionState.invalidateResume()
            self.resumeAfterSeek = false
            item.cancelPendingSeeks()
            if kind == .loop { self.abStart = nil; self.abRange = nil }
            player.pause()
            self.isPlaying = false
            self.position = PlaybackStateRules.observedPosition(player.currentTime().seconds)
            self.refreshSleepFade()
            self.refreshBuffering()
            self.updateNowPlaying()
            self.saveSession()
            self.errorMessage = kind == .loop
                ? "Tua lặp A–B quá lâu; đã hủy lặp và tạm dừng. Hãy kiểm tra vị trí."
                : "Tua đến dấu quá lâu; đã hủy và tạm dừng. Hãy kiểm tra vị trí."
        }
    }

    func retryCurrentPlayback() {
        guard let track = current else { return }
        let restore = PlaybackStateRules.safeResumePosition(position)
        if restore > 0 {
            start(track, autoplay: false, preserveListeningProgress: true)
            requestRestorationSeek(restore)
            resume()
        } else {
            start(track, preserveListeningProgress: true)
        }
    }

    func toggle() { if isPlaying { pause() } else { resume() } }

    func pause() {
        flushListenEventDuration(force: true)
        interruptionState.invalidateResume()
        resumeAfterSeek = false
        scrobbleProgress.interrupt()
        localListenProgress.interrupt()
        player?.pause()
        isPlaying = false
        refreshBuffering()
        updateNowPlaying()
        saveSession()
    }

    func resume() {
        interruptionState.invalidateResume()
        if canRetryPlayback { retryCurrentPlayback(); return }
        guard let player = player else { if let first = tracks.first { play(first) }; return }
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try AVAudioSession.sharedInstance().setActive(true)
            interruptionState.reset()
        } catch { errorMessage = "Không thể kích hoạt âm thanh; hãy thử lại khi gián đoạn kết thúc."; return }
        if PlaybackStateRules.canCapturePosition(restorationPending: restorationSeekID != nil, bookmarkPending: bookmarkSeekID != nil, loopPending: abSeekID != nil) && PlaybackStateRules.shouldRestartAtEnd(position: position, duration: duration) {
            // Phát lại từ đầu là một lượt mới, khác với thử lại sau lỗi giữa bài.
            scrobbleProgress = ScrobbleProgress()
            flushListenEventDuration(force: true)
            localListenProgress = ScrobbleProgress()
            activeListenEventID = nil
            requestRestorationSeek(0, userInitiated: true)
        }
        // Metadata có thể đã đổi khi đang phát; chỉ đổi hệ số khi player còn tạm dừng.
        if let current = current, current.stableID == nil { captureLocalReplayGain(current); refreshSleepFade() }
        if restorationSeekID != nil || bookmarkSeekID != nil || abSeekID != nil {
            resumeAfterSeek = true
            isPlaying = true
            refreshBuffering()
            updateNowPlaying()
            return
        }
        player.play()
        isPlaying = true
        if let current = current { rememberPlay(current) }
        refreshBuffering()
        updateNowPlaying()
    }

    func markABStart() -> Bool {
        guard PlaybackStateRules.canCapturePosition(restorationPending: restorationSeekID != nil, bookmarkPending: bookmarkSeekID != nil, loopPending: abSeekID != nil),
              current != nil, duration.isFinite, duration > 0, position.isFinite,
              position >= 0, position + ABRepeatRange.minimumLength <= duration else { return false }
        abSeekID = nil
        abStart = position
        abRange = nil
        refreshSleepFade()
        return true
    }

    func markABEnd() -> Bool {
        guard PlaybackStateRules.canCapturePosition(restorationPending: restorationSeekID != nil, bookmarkPending: bookmarkSeekID != nil, loopPending: abSeekID != nil),
              let start = abStart, let range = ABRepeatRange.make(start: start, end: position, duration: duration) else { return false }
        abSeekID = nil
        abRange = range
        refreshSleepFade()
        return true
    }

    func clearABRepeat() {
        if abSeekID != nil {
            abSeekID = nil
            seekTimeoutTask?.cancel()
            seekTimeoutTask = nil
            player?.currentItem?.cancelPendingSeeks()
            if resumeAfterSeek { resumeAfterSeek = false; isPlaying = false; player?.pause(); refreshBuffering() }
        }
        abStart = nil
        abRange = nil
        refreshSleepFade()
    }

    private func loopAB(on observedPlayer: AVPlayer, item: AVPlayerItem, restartAtEnd: Bool = false) {
        guard PlaybackStateRules.canCapturePosition(restorationPending: restorationSeekID != nil, bookmarkPending: bookmarkSeekID != nil, loopPending: abSeekID != nil),
              let range = abRange else { return }
        let token = UUID()
        abSeekID = token
        scrobbleProgress.interrupt()
        localListenProgress.interrupt()
        armAuxiliarySeekTimeout(.loop, token: token, player: observedPlayer, item: item)
        observedPlayer.seek(to: CMTime(seconds: range.start, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero) { [weak self, weak observedPlayer, weak item] finished in
            Task { @MainActor in
                guard let self = self, let observedPlayer = observedPlayer, let item = item,
                      self.player === observedPlayer, observedPlayer.currentItem === item,
                      self.abSeekID == token else { return }
                self.abSeekID = nil
                self.seekTimeoutTask?.cancel()
                self.seekTimeoutTask = nil
                let deferred = self.resumeAfterSeek
                self.resumeAfterSeek = false
                self.position = PlaybackStateRules.observedPosition(observedPlayer.currentTime().seconds)
                if !finished {
                    self.interruptionState.invalidateResume()
                    self.clearABRepeat()
                    observedPlayer.pause()
                    self.isPlaying = false
                    self.errorMessage = "Không thể tua để lặp đoạn A–B; đã tạm dừng và tắt lặp đoạn."
                } else if self.isPlaying && self.abRange == range && (restartAtEnd || deferred) {
                    observedPlayer.play()
                }
                self.refreshSleepFade()
                self.refreshBuffering()
                self.updateNowPlaying()
                self.saveSession()
            }
        }
    }

    func seek(to seconds: Double) {
        guard player?.currentItem != nil, let target = PlaybackStateRules.manualSeekTarget(seconds, duration: duration) else { return }
        requestRestorationSeek(target, userInitiated: true)
        refreshSleepFade()
    }

    private func persistBookmarks() {
        if let data = try? JSONEncoder().encode(bookmarks) { UserDefaults.standard.set(data, forKey: "onye.bookmarks") }
    }

    func saveCurrentBookmark() -> Bool {
        guard PlaybackStateRules.canCapturePosition(restorationPending: restorationSeekID != nil, bookmarkPending: bookmarkSeekID != nil, loopPending: abSeekID != nil),
              let track = current, localIndex.matches(track),
              AudioLibraryScan.isAvailable(track.url, in: folder),
              duration.isFinite, duration > 0, position.isFinite, position <= duration,
              let updated = LocalBookmarks.setting(id: track.id, seconds: position, in: bookmarks),
              let data = try? JSONEncoder().encode(updated) else { return false }
        UserDefaults.standard.set(data, forKey: "onye.bookmarks")
        bookmarks = updated
        return true
    }

    func removeAllBookmarks(expected: [String: Double]) -> Bool {
        guard let updated = LocalBookmarks.cleared(expected: expected, current: bookmarks),
              let data = try? JSONEncoder().encode(updated) else { return false }
        UserDefaults.standard.set(data, forKey: "onye.bookmarks")
        bookmarks = updated
        return true
    }

    func removeBookmarks(_ ids: Set<String>) {
        var updated = bookmarks
        for id in ids { updated.removeValue(forKey: id) }
        guard let data = try? JSONEncoder().encode(updated) else { errorMessage = "Không thể xóa dấu vị trí."; return }
        UserDefaults.standard.set(data, forKey: "onye.bookmarks")
        bookmarks = updated
    }

    func editLocalBookmark(id: String, original: Double, seconds: Double) -> LocalBookmarkEditOutcome {
        guard LocalBookmarks.isPositionValid(seconds) else { return .invalid }
        guard bookmarks[id] == original else { return .stale }
        guard seconds != original else { return .unchanged }
        guard let updated = LocalBookmarkEditing.proposed(id: id, original: original, newPosition: seconds, current: bookmarks),
              let data = try? JSONEncoder().encode(updated) else { return .encodingFailed }
        UserDefaults.standard.set(data, forKey: "onye.bookmarks")
        bookmarks = updated
        bookmarkEditUndo = LocalBookmarkEditUndo(id: id, original: original, expected: seconds)
        return .saved
    }

    func undoLocalBookmarkEdit() -> LocalBookmarkEditOutcome {
        guard let undo = bookmarkEditUndo else { return .stale }
        guard let updated = LocalBookmarkEditing.restored(undo, current: bookmarks) else {
            bookmarkEditUndo = nil
            return .stale
        }
        guard let data = try? JSONEncoder().encode(updated) else { return .encodingFailed }
        UserDefaults.standard.set(data, forKey: "onye.bookmarks")
        bookmarks = updated
        bookmarkEditUndo = nil
        return .saved
    }

    private func requestBookmarkSeek(_ target: Double, player: AVPlayer, item: AVPlayerItem) {
        let token = UUID()
        bookmarkSeekID = token
        scrobbleProgress.interrupt()
        localListenProgress.interrupt()
        armAuxiliarySeekTimeout(.bookmark, token: token, player: player, item: item)
        player.seek(to: CMTime(seconds: target, preferredTimescale: 600)) { [weak self, weak player, weak item] finished in
            Task { @MainActor in
                guard let self = self, let player = player, let item = item,
                      self.player === player, player.currentItem === item, self.bookmarkSeekID == token else { return }
                self.bookmarkSeekID = nil
                self.seekTimeoutTask?.cancel()
                self.seekTimeoutTask = nil
                let deferred = self.resumeAfterSeek
                self.resumeAfterSeek = false
                let actual = player.currentTime().seconds
                self.position = PlaybackStateRules.observedPosition(actual)
                if finished && deferred && self.isPlaying { player.play(); if let current = self.current { self.rememberPlay(current) } }
                if !finished {
                    self.interruptionState.invalidateResume()
                    player.pause()
                    self.isPlaying = false
                    self.errorMessage = "Không thể tua đến dấu vị trí; đã tạm dừng."
                } else if LocalBookmarks.seekIsApproximate(requested: target, actual: actual) {
                    self.errorMessage = "Vị trí thực tế lệch dấu hơn 2 giây; tệp có thể đã thay đổi hoặc chỉ hỗ trợ tua xấp xỉ."
                }
                self.refreshSleepFade()
                self.refreshBuffering()
                self.updateNowPlaying()
                self.saveSession()
            }
        }
    }

    func seekToCurrentBookmark() -> Bool {
        guard PlaybackStateRules.canCapturePosition(restorationPending: restorationSeekID != nil, bookmarkPending: bookmarkSeekID != nil, loopPending: abSeekID != nil),
              let track = current, track.stableID == nil, let player = player, let item = player.currentItem,
              let target = LocalBookmarks.currentTrackTarget(bookmarks[track.id], duration: duration) else { return false }
        requestBookmarkSeek(target, player: player, item: item)
        return true
    }

    /// Mở vị trí ở trạng thái tạm dừng, không tự phát.
    func openBookmark(_ id: String, expectedPosition: Double, expectedFile: AudioDeletionSnapshot) -> Bool {
        guard LibraryOperationPolicy.canRestore(isImporting: isImporting, isDownloading: isDownloading, isBulkDownloading: isBulkDownloading),
              LocalBookmarks.matchesOpenPosition(expected: expectedPosition, current: bookmarks[id]),
              let target = bookmarks[id],
              let track = localIndex.unique[id],
              expectedFile.url == track.url.standardizedFileURL, AudioDeletionPolicy.matches(expectedFile, folder: folder) else { return false }
        queue = [track]
        shuffleNavigator.reset(queue: [track.id], current: track.id)
        start(track, autoplay: false)
        guard let player = player, let item = player.currentItem else { return false }
        requestBookmarkSeek(target, player: player, item: item)
        return true
    }

    func shareAudio(_ track: Track) -> AudioShareDraft? {
        let available = localIndex.available
        guard localIndex.matches(track), let url = AudioSharePolicy.validURL(candidate: track.url, folder: folder,
                                                  isLocal: track.stableID == nil, available: available) else {
            errorMessage = "Chỉ chia sẻ được bản sao âm thanh còn trên máy trong thư viện Onye."
            return nil
        }
        return AudioShareDraft(url: url)
    }

    func audioDeletionDraft(_ track: Track) -> AudioDeletionDraft? {
        guard LibraryOperationPolicy.canRestore(isImporting: isImporting, isDownloading: isDownloading, isBulkDownloading: isBulkDownloading),
              localIndex.matches(track),
              let snapshot = AudioDeletionPolicy.capture(track.url, folder: folder) else {
            errorMessage = "Không thể chuẩn bị xóa: hãy đợi nhập/tải xong và kiểm tra tệp còn trong thư viện."
            return nil
        }
        return AudioDeletionDraft(track: track, snapshot: snapshot, impact: audioDeletionImpact(track.id))
    }

    private func audioDeletionImpact(_ id: String) -> AudioDeletionImpact? {
        let lyricKey = "onye.lrc." + Data(id.utf8).base64EncodedString()
        return AudioDeletionImpactPolicy.capture(id: id, playlists: playlists, sessions: namedSessions,
            favorites: favorites, bookmarks: bookmarks, hasLyrics: UserDefaults.standard.object(forKey: lyricKey) != nil,
            hasOverrides: trackOverrides[id] != nil)
    }

    func deleteImportedTrack(_ draft: AudioDeletionDraft, mode: AudioDeletionMode) {
        let track = draft.track
        guard LibraryOperationPolicy.canRestore(isImporting: isImporting, isDownloading: isDownloading, isBulkDownloading: isBulkDownloading),
              localIndex.matches(track),
              AudioDeletionPolicy.matches(draft.snapshot, folder: folder) else {
            errorMessage = "Tệp hoặc thư viện đã thay đổi, hoặc đang nhập/tải; chưa xóa. Hãy kiểm tra và xác nhận lại."
            return
        }
        if mode.removesAssociatedData && !AudioDeletionImpactPolicy.summaryStillMatches(draft.impact, audioDeletionImpact(track.id)) {
            errorMessage = "Liên kết hoặc thông tin tổng hợp đã thay đổi, hoặc vượt giới hạn kiểm tra; chưa xóa tệp và dữ liệu. Hãy mở lại xác nhận hoặc chọn chỉ xóa tệp."
            return
        }
        let expected = draft.snapshot.url
        do {
            try FileManager.default.removeItem(at: expected)
            // Tránh hoàn tác vào tệp khác được nhập lại sau khi xóa trùng tên.
            batchOverrideUndo = nil
            playlistRemovalUndo = nil
            playlistSortUndo = nil
            playlistAddUndo = nil
            playlistRelinkUndo = nil
            if current?.id == track.id {
                pause()
                seekTimeoutTask?.cancel()
                seekTimeoutTask = nil
                restorationSeekID = nil
                bookmarkSeekID = nil
                abSeekID = nil
                player?.currentItem?.cancelPendingSeeks()
                if let observer = endObserver { NotificationCenter.default.removeObserver(observer); endObserver = nil }
                if let observer = playbackFailureObserver { NotificationCenter.default.removeObserver(observer); playbackFailureObserver = nil }
                playerTimeControlObserver?.invalidate()
                playerTimeControlObserver = nil
                isBuffering = false
                canRetryPlayback = false
                itemStatusObserver?.invalidate()
                itemStatusObserver = nil
                if let observer = timeObserver, let player = player { player.removeTimeObserver(observer); timeObserver = nil }
                player = nil
                originalPitchAlgorithm = nil
                clearABRepeat()
                current = nil
                position = 0
                duration = 0
                MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
                UserDefaults.standard.removeObject(forKey: "onye.session")
            }
            queue.removeAll { $0.id == track.id }
            if mode.removesAssociatedData {
                favorites.remove(track.id)
                UserDefaults.standard.set(Array(favorites), forKey: "onye.favorites")
                recentIDs.removeAll { $0 == track.id }
                localPlayCounts.removeValue(forKey: track.id)
                localLastListens.removeValue(forKey: track.id)
                bookmarks.removeValue(forKey: track.id)
                persistBookmarks()
                persistLastListens()
                persistPlayCounts()
                UserDefaults.standard.set(recentIDs, forKey: "onye.recent")
                for index in playlists.indices { playlists[index].trackIDs.removeAll { $0 == track.id } }
                savePlaylists()
                trackOverrides.removeValue(forKey: track.id)
                if let data = try? JSONEncoder().encode(trackOverrides) { UserDefaults.standard.set(data, forKey: "onye.track.overrides") }
                let coverURL = coverOverrideURL(track.id)
                if FileManager.default.fileExists(atPath: coverURL.path) {
                    do { try FileManager.default.removeItem(at: coverURL) }
                    catch { errorMessage = "Đã xóa bài nhạc, nhưng không xóa được ảnh bìa tùy chọn của bài. Ảnh cũ có thể xuất hiện nếu nhập lại đúng tên tệp." }
                }
                let lyricKey = "onye.lrc." + Data(track.id.utf8).base64EncodedString()
                UserDefaults.standard.removeObject(forKey: lyricKey)
                UserDefaults.standard.removeObject(forKey: "onye.lrc.offset." + Data(track.id.utf8).base64EncodedString())
            }
            metadata.removeValue(forKey: track.id)
            artworkCache.removeObject(forKey: track.id as NSString)
            localArtworkTasks[track.id]?.cancel()
            localArtworkTasks.removeValue(forKey: track.id)
            localArtworkTaskIDs.removeValue(forKey: track.id)
            offlineInfo.removeValue(forKey: track.id)
            if let encoded = try? JSONEncoder().encode(offlineInfo) { UserDefaults.standard.set(encoded, forKey: "onye.offline.info") }
            reload()
            if current != nil { saveSession() }
        } catch {
            errorMessage = "Không xóa được tệp: " + error.localizedDescription
        }
    }

    private func savePlaylists() {
        guard let data = try? JSONEncoder().encode(playlists) else {
            errorMessage = "Không thể lưu playlist."
            return
        }
        UserDefaults.standard.set(data, forKey: "onye.playlists")
    }

    func queuePlaylistPlan() -> QueuePlaylistPlan {
        let index = localIndex
        let items = queue.map { QueuePlaylistItem(id: $0.id, isLocal: $0.stableID == nil, snapshotURL: $0.url) }
        return QueuePlaylistPolicy.make(items: items, available: index.available, matchesSnapshot: { item in
            guard let url = item.snapshotURL else { return false }
            return index.matches(id: item.id, url: url)
        })
    }

    func saveQueueAsPlaylist(name: String, expected: QueuePlaylistPlan) -> (plan: QueuePlaylistPlan?, error: String?) {
        guard let clean = PlaylistPolicy.name(name) else { return (nil, "Tên playlist không được để trống.") }
        guard playlists.count < PlaylistPolicy.maximumPlaylists else { return (nil, "Đã đạt giới hạn số playlist.") }
        let plan = queuePlaylistPlan()
        guard plan == expected else { return (nil, "Hàng đợi hoặc thư viện đã thay đổi. Hãy xem trước lại.") }
        guard !plan.ids.isEmpty else { return (nil, "Không có bài trên máy hợp lệ để lưu. Bài máy chủ không được lưu vào playlist cục bộ.") }
        let playlist = LocalPlaylist(id: UUID(), name: clean, trackIDs: plan.ids)
        let updated = playlists + [playlist]
        guard let data = try? JSONEncoder().encode(updated) else { return (nil, "Không thể mã hóa playlist; chưa thay đổi thư viện.") }
        UserDefaults.standard.set(data, forKey: "onye.playlists")
        playlists = updated
        return (plan, nil)
    }

    func collectionPlaylistPlan(items: [QueuePlaylistItem]) -> QueuePlaylistPlan {
        let index = localIndex
        return QueuePlaylistPolicy.make(items: items, available: index.available, matchesSnapshot: { item in
            guard let url = item.snapshotURL else { return false }
            return index.matches(id: item.id, url: url)
        })
    }

    func saveCollectionAsPlaylist(name: String, items: [QueuePlaylistItem], expected: QueuePlaylistPlan) -> (plan: QueuePlaylistPlan?, error: String?) {
        guard let clean = PlaylistPolicy.name(name) else { return (nil, "Tên playlist không được để trống.") }
        guard playlists.count < PlaylistPolicy.maximumPlaylists else { return (nil, "Đã đạt giới hạn số playlist.") }
        let plan = collectionPlaylistPlan(items: items)
        guard plan == expected else { return (nil, "Thư viện hoặc các mục có thể lưu đã thay đổi. Hãy xem trước và xác nhận lại.") }
        guard !plan.ids.isEmpty else { return (nil, "Không có bài cục bộ hợp lệ để lưu.") }
        let updated = playlists + [LocalPlaylist(id: UUID(), name: clean, trackIDs: plan.ids)]
        guard let data = try? JSONEncoder().encode(updated) else { return (nil, "Không thể mã hóa playlist; chưa thay đổi thư viện.") }
        UserDefaults.standard.set(data, forKey: "onye.playlists")
        playlists = updated
        return (plan, nil)
    }

    func playlistComparison(a: UUID, b: UUID, operation: PlaylistCompareOperation, keepMissing: Bool) -> PlaylistComparePlan? {
        guard let first = playlists.first(where: { $0.id == a }),
              let second = playlists.first(where: { $0.id == b }) else { return nil }
        return PlaylistCompare.make(a: first, b: second, operation: operation, keepMissing: keepMissing,
                                    available: localIndex.available, ambiguous: localIndex.ambiguous)
    }

    func savePlaylistComparison(_ plan: PlaylistComparePlan, name: String) -> String? {
        guard let clean = PlaylistPolicy.name(name) else { return "Tên playlist không được để trống." }
        guard playlists.count < PlaylistPolicy.maximumPlaylists else { return "Đã đạt giới hạn số playlist." }
        guard let first = playlists.first(where: { $0.id == plan.sourceA }),
              let second = playlists.first(where: { $0.id == plan.sourceB }),
              PlaylistCompare.stillValid(plan, a: first, b: second,
                  available: localIndex.available, ambiguous: localIndex.ambiguous) else {
            return "Danh sách nguồn hoặc trạng thái tệp đã thay đổi; hãy xem trước lại."
        }
        guard !plan.result.isEmpty else { return "Kết quả rỗng; không tạo playlist." }
        let updated = playlists + [LocalPlaylist(id: UUID(), name: clean, trackIDs: plan.result)]
        guard let data = try? JSONEncoder().encode(updated) else { return "Không thể mã hóa playlist; chưa thay đổi dữ liệu." }
        UserDefaults.standard.set(data, forKey: "onye.playlists")
        playlists = updated
        return nil
    }

    func createPlaylist(_ name: String) {
        guard let clean = PlaylistPolicy.name(name) else { errorMessage = "Tên playlist không được để trống."; return }
        guard playlists.count < PlaylistPolicy.maximumPlaylists else { errorMessage = "Đã đạt giới hạn số playlist."; return }
        playlists.append(LocalPlaylist(id: UUID(), name: clean, trackIDs: []))
        savePlaylists()
    }

    func m3uMetadataPlan(_ input: M3UExtendedInput) -> M3UMetadataPlan? {
        guard tracks.count <= M3UMetadataImport.maximumTracks else { return nil }
        let candidates = tracks.compactMap { track -> M3UMetadataTrack? in
            guard track.stableID == nil, let artist = effectiveArtist(track) else { return nil }
            return M3UMetadataTrack(id: track.id, title: displayTitle(track), artist: artist)
        }
        return M3UMetadataImport.resolve(input, tracks: candidates, ambiguousIDs: localIndex.ambiguous)
    }

    func importM3U(name: String, parsed: M3UCodec.ParseResult, keepMissing: Bool, expected: M3UCodec.ImportPlan) -> (imported: Int, missing: Int, ambiguous: Int)? {
        guard playlists.count < PlaylistPolicy.maximumPlaylists, !parsed.names.isEmpty else { return nil }
        let plan = M3UCodec.plan(parsed, available: localIndex.available, keepMissing: keepMissing, ambiguous: localIndex.ambiguous)
        guard plan == expected, !plan.included.isEmpty else { return nil }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let playlistName = String((trimmed.isEmpty ? "Playlist đã nhập" : trimmed).prefix(300))
        let updated = playlists + [LocalPlaylist(id: UUID(), name: playlistName, trackIDs: plan.included)]
        guard let data = try? JSONEncoder().encode(updated) else { return nil }
        UserDefaults.standard.set(data, forKey: "onye.playlists")
        playlists = updated
        return (plan.availableCount, plan.missingCount, plan.ambiguousCount)
    }

    func missingPlaylistIDs(_ id: UUID) -> [String] {
        guard let playlist = playlists.first(where: { $0.id == id }) else { return [] }
        let existing = Set(tracks.filter { $0.stableID == nil }.map(\.id))
        return playlist.trackIDs.filter { !existing.contains($0) }
    }

    func playlistRelinkPlan(_ playlistID: UUID, missing: String, replacement: String) -> PlaylistRelinkPlan? {
        guard LibraryOperationPolicy.canRestore(isImporting: isImporting, isDownloading: isDownloading, isBulkDownloading: isBulkDownloading),
              let playlist = playlists.first(where: { $0.id == playlistID }),
              let track = localIndex.unique[replacement],
              let snapshot = AudioDeletionPolicy.capture(track.url, folder: folder),
              let returned = try? AudioLibraryScan.conservativelyPresent([missing], in: folder), returned.isEmpty,
              var plan = PlaylistRelinkPolicy.plan(playlistID: playlistID, ids: playlist.trackIDs,
                  available: Set(tracks.filter { $0.stableID == nil }.map(\.id)), missing: missing, replacement: replacement) else { return nil }
        plan.replacementSnapshot = snapshot
        return plan
    }

    func applyPlaylistRelink(_ plan: PlaylistRelinkPlan) -> Bool {
        guard LibraryOperationPolicy.canRestore(isImporting: isImporting, isDownloading: isDownloading, isBulkDownloading: isBulkDownloading),
              let index = playlists.firstIndex(where: { $0.id == plan.playlistID }),
              let track = localIndex.unique[plan.replacementID],
              let snapshot = plan.replacementSnapshot, snapshot.url == track.url.standardizedFileURL,
              AudioDeletionPolicy.matches(snapshot, folder: folder),
              let returned = try? AudioLibraryScan.conservativelyPresent([plan.missingID], in: folder), returned.isEmpty,
              PlaylistRelinkPolicy.stillValid(plan, ids: playlists[index].trackIDs,
                  available: Set(tracks.filter { $0.stableID == nil }.map(\.id))) else { return false }
        var updated = playlists
        updated[index].trackIDs = plan.after
        guard let data = try? JSONEncoder().encode(updated) else { return false }
        UserDefaults.standard.set(data, forKey: "onye.playlists")
        playlists = updated
        playlistRelinkUndo = PlaylistRemovalUndo(playlistID: plan.playlistID, before: plan.before, expected: plan.after)
        return true
    }

    func undoPlaylistRelink(_ playlistID: UUID) -> PlaylistRemovalUndoResult {
        guard let undo = playlistRelinkUndo, undo.playlistID == playlistID,
              let index = playlists.firstIndex(where: { $0.id == playlistID }) else { return .unavailable }
        guard let original = undo.restoredIDs(current: playlists[index].trackIDs) else { playlistRelinkUndo = nil; return .conflict }
        var updated = playlists
        updated[index].trackIDs = original
        guard let data = try? JSONEncoder().encode(updated) else { return .encodingFailed }
        UserDefaults.standard.set(data, forKey: "onye.playlists")
        playlists = updated
        playlistRelinkUndo = nil
        return .restored
    }

    @discardableResult
    func removeMissingFromPlaylist(_ id: UUID, ids: Set<String>) -> PlaylistMissingRemovalPlan? {
        guard LibraryOperationPolicy.canRestore(isImporting: isImporting, isDownloading: isDownloading, isBulkDownloading: isBulkDownloading),
              let index = playlists.firstIndex(where: { $0.id == id }),
              ids.count <= PlaylistPolicy.maximumRemovalBatch,
              let returned = try? AudioLibraryScan.conservativelyPresent(ids, in: folder),
              let plan = PlaylistMissingRemoval.plan(ids: playlists[index].trackIDs,
                  available: Set(tracks.map(\.id)).union(returned), selected: ids) else { return nil }
        guard plan.removed > 0 else { return plan }
        let before = playlists[index].trackIDs
        var updated = playlists
        updated[index].trackIDs = plan.result
        guard let data = try? JSONEncoder().encode(updated) else { return nil }
        UserDefaults.standard.set(data, forKey: "onye.playlists")
        playlists = updated
        playlistRemovalUndo = PlaylistRemovalUndo(playlistID: id, before: before, expected: plan.result)
        return plan
    }

    @discardableResult
    func putSmartCollection(_ collection: SavedSmartCollection) -> Bool {
        guard collection.isValid else { return false }
        var updated = smartCollections
        if let index = updated.firstIndex(where: { $0.id == collection.id }) { updated[index] = collection }
        else {
            guard updated.count < SavedSmartCollectionPolicy.maximum else { return false }
            updated.append(collection)
        }
        guard SavedSmartCollectionPolicy.valid(updated), let data = try? JSONEncoder().encode(updated) else { return false }
        UserDefaults.standard.set(data, forKey: "onye.smart.collections")
        smartCollections = updated
        return true
    }

    func deleteSmartCollection(_ id: UUID) -> Bool {
        guard smartCollections.contains(where: { $0.id == id }) else { return false }
        let updated = smartCollections.filter { $0.id != id }
        guard let data = try? JSONEncoder().encode(updated) else { return false }
        UserDefaults.standard.set(data, forKey: "onye.smart.collections")
        smartCollections = updated
        return true
    }

    func exportPlaylistReport(_ id: UUID) -> Data? {
        guard let playlist = playlists.first(where: { $0.id == id }), playlist.trackIDs.count <= PlaylistPolicy.maximumTracks else { return nil }
        let byID = localIndex.unique
        let rows = playlist.trackIDs.map { id -> PlaylistReportRow in
            guard let track = byID[id] else { return PlaylistReportRow(filename: id, title: "", artist: "", album: "", available: localIndex.ambiguous.contains(id)) }
            return PlaylistReportRow(filename: id, title: displayTitle(track), artist: displayArtist(track), album: displayAlbum(track), available: true)
        }
        return PlaylistReport.encode(rows)
    }

    func exportM3UPlan(_ id: UUID, scope: M3UExportScope, extended: Bool = false) -> M3UExportPlan? {
        guard let playlist = playlists.first(where: { $0.id == id }) else { return nil }
        var metadata: [String: M3UExtendedEntry]? = extended ? [:] : nil
        if extended {
            let selected = Set(playlist.trackIDs)
            for track in localIndex.unique.values where selected.contains(track.id) {
                if let artist = effectiveArtist(track) {
                    metadata?[track.id] = M3UExtendedEntry(artist: artist, title: displayTitle(track))
                }
            }
        }
        return M3UCodec.planExport(names: playlist.trackIDs, available: localIndex.available, scope: scope, metadata: metadata)
    }

    @discardableResult
    func duplicatePlaylist(_ id: UUID) -> Bool {
        guard playlists.count < PlaylistPolicy.maximumPlaylists,
              let source = playlists.first(where: { $0.id == id }) else { return false }
        playlists.append(LocalPlaylist(id: UUID(), name: PlaylistPolicy.copyName(source.name), trackIDs: source.trackIDs, coverStyle: PlaylistCoverStyle.duplicate(source.coverStyle)))
        savePlaylists()
        return true
    }

    func renamePlaylist(_ id: UUID, to name: String) {
        guard let clean = PlaylistPolicy.name(name), let index = playlists.firstIndex(where: { $0.id == id }) else {
            errorMessage = "Tên playlist không được để trống hoặc playlist không còn tồn tại."; return
        }
        playlists[index].name = clean
        savePlaylists()
    }

    /// nil: không thể áp dụng; false: đã đúng thứ tự; true: đã sắp xếp.
    func sortPlaylist(_ id: UUID, order: LibrarySort) -> Bool? {
        guard let index = playlists.firstIndex(where: { $0.id == id }) else { return nil }
        let before = playlists[index].trackIDs
        let idSet = Set(before)
        var keys: [String: LibrarySortKey] = [:]
        for track in localIndex.unique.values where idSet.contains(track.id) {
            keys[track.id] = LibrarySortKey(id: track.id, filename: track.url.lastPathComponent, title: displayTitle(track), artist: effectiveArtist(track),
                                           album: effectiveAlbum(track), createdAt: track.fileCreatedAt,
                                           playCount: localPlayCounts[track.id] ?? 0, lastListenedAt: localLastListens[track.id])
        }
        guard let sorted = PlaylistPolicy.sortedIDs(before, keys: keys, order: order) else { return nil }
        guard sorted != before else { return false }
        var updated = playlists
        updated[index].trackIDs = sorted
        guard let data = try? JSONEncoder().encode(updated) else { return nil }
        UserDefaults.standard.set(data, forKey: "onye.playlists")
        playlists = updated
        playlistSortUndo = PlaylistRemovalUndo(playlistID: id, before: before, expected: sorted)
        return true
    }

    func undoPlaylistSort(_ id: UUID) -> PlaylistRemovalUndoResult {
        guard let undo = playlistSortUndo, undo.playlistID == id,
              let index = playlists.firstIndex(where: { $0.id == id }) else { return .unavailable }
        guard let original = undo.restoredIDs(current: playlists[index].trackIDs) else {
            playlistSortUndo = nil
            return .conflict
        }
        var updated = playlists
        updated[index].trackIDs = original
        guard let data = try? JSONEncoder().encode(updated) else { return .encodingFailed }
        UserDefaults.standard.set(data, forKey: "onye.playlists")
        playlists = updated
        playlistSortUndo = nil
        return .restored
    }

    func movePlaylistTracks(_ id: UUID, from source: IndexSet, to destination: Int) -> Bool {
        guard !PlaylistOrderLock.isLocked(defaults: .standard),
              let index = playlists.firstIndex(where: { $0.id == id }) else { return false }
        let before = playlists[index].trackIDs
        guard before.count <= PlaylistPolicy.maximumTracks, Set(before).count == before.count else { return false }
        let visibleIDs = localIndex.available
        let result = LibraryRules.moveVisible(ids: before, available: visibleIDs, source: source, destination: destination)
        guard result != before else { return false }
        var updated = playlists
        updated[index].trackIDs = result
        guard let data = try? JSONEncoder().encode(updated) else { return false }
        UserDefaults.standard.set(data, forKey: "onye.playlists")
        playlists = updated
        playlistSortUndo = PlaylistRemovalUndo(playlistID: id, before: before, expected: result)
        return true
    }

    func deleteReviewedPlaylists(_ review: PlaylistDeletionReview) -> Bool {
        guard let remaining = review.remaining(current: playlists),
              let data = try? JSONEncoder().encode(remaining) else { return false }
        UserDefaults.standard.set(data, forKey: "onye.playlists")
        playlists = remaining
        return true
    }

    func add(_ track: Track, to playlistID: UUID) {
        guard let index = playlists.firstIndex(where: { $0.id == playlistID }),
              !playlists[index].trackIDs.contains(track.id) else { return }
        guard PlaylistPolicy.canAdd(trackID: track.id, isLocal: localIndex.matches(track),
                                    count: playlists[index].trackIDs.count) else {
            errorMessage = "Playlist cục bộ chỉ nhận bài trong thư viện trên máy và có tối đa 50.000 bài."
            return
        }
        playlists[index].trackIDs.append(track.id)
        savePlaylists()
    }

    func playlistTransferPlan(source: UUID, target: UUID, keepMissing: Bool, batchIndex: Int, selectedIDs: Set<String>?) -> PlaylistTransferPlan? {
        guard let from = playlists.first(where: { $0.id == source }), let to = playlists.first(where: { $0.id == target }) else { return nil }
        return PlaylistTransfer.make(source: from, target: to, available: localIndex.available, keepMissing: keepMissing, batchIndex: batchIndex, selectedIDs: selectedIDs)
    }

    func applyPlaylistTransfer(_ plan: PlaylistTransferPlan) -> Bool {
        guard LibraryOperationPolicy.canRestore(isImporting: isImporting, isDownloading: isDownloading, isBulkDownloading: isBulkDownloading),
              let source = playlists.first(where: { $0.id == plan.sourceID }),
              let targetIndex = playlists.firstIndex(where: { $0.id == plan.targetID }), !plan.appended.isEmpty,
              PlaylistTransfer.stillValid(plan, source: source, target: playlists[targetIndex],
                  available: localIndex.available) else { return false }
        var updated = playlists
        updated[targetIndex].trackIDs.append(contentsOf: plan.appended)
        guard let data = try? JSONEncoder().encode(updated) else { return false }
        let undo = PlaylistRemovalUndo(playlistID: plan.targetID, before: plan.targetBefore, expected: updated[targetIndex].trackIDs)
        UserDefaults.standard.set(data, forKey: "onye.playlists")
        playlists = updated
        playlistAddUndo = undo
        return true
    }

    func reviewedPlaylistAdd(playlistID: UUID, selected: Set<String>) -> PlaylistReviewedAdd? {
        guard let playlist = playlists.first(where: { $0.id == playlistID }) else { return nil }
        return PlaylistReviewedAdd.make(playlist: playlist,
            libraryIDs: tracks.filter { localIndex.matches($0) }.map(\.id), selected: selected)
    }

    func applyReviewedPlaylistAdd(_ review: PlaylistReviewedAdd) -> Bool {
        guard LibraryOperationPolicy.canRestore(isImporting: isImporting, isDownloading: isDownloading, isBulkDownloading: isBulkDownloading),
              let playlist = playlists.first(where: { $0.id == review.playlistID }), !review.appended.isEmpty,
              review.isValid(playlist: playlist, libraryIDs: tracks.filter { localIndex.matches($0) }.map(\.id)),
              let result = addMany(review.orderedSelected, to: review.playlistID) else { return false }
        return result.appended == review.appended && result.duplicateCount == review.duplicates &&
            result.unavailableCount == 0 && result.overLimitCount == review.overLimit
    }

    func addMany(_ ids: [String], to playlistID: UUID) -> PlaylistAddPlan? {
        guard let index = playlists.firstIndex(where: { $0.id == playlistID }) else { return nil }
        let plan = PlaylistPolicy.planAdd(existing: playlists[index].trackIDs, candidates: ids,
                                          available: localIndex.available)
        guard !plan.appended.isEmpty else { return plan }
        let before = playlists[index].trackIDs
        var updated = playlists
        updated[index].trackIDs.append(contentsOf: plan.appended)
        guard let data = try? JSONEncoder().encode(updated) else { return nil }
        let undo = PlaylistRemovalUndo(playlistID: playlistID, before: before, expected: updated[index].trackIDs)
        UserDefaults.standard.set(data, forKey: "onye.playlists")
        playlists = updated
        playlistAddUndo = undo
        return plan
    }

    func undoPlaylistAdd(_ playlistID: UUID) -> PlaylistRemovalUndoResult {
        guard let undo = playlistAddUndo, undo.playlistID == playlistID,
              let index = playlists.firstIndex(where: { $0.id == playlistID }) else { return .unavailable }
        guard let original = undo.restoredIDs(current: playlists[index].trackIDs) else {
            playlistAddUndo = nil
            return .conflict
        }
        var updated = playlists
        updated[index].trackIDs = original
        guard let data = try? JSONEncoder().encode(updated) else { return .encodingFailed }
        UserDefaults.standard.set(data, forKey: "onye.playlists")
        playlists = updated
        playlistAddUndo = nil
        return .restored
    }

    func playlistPossibleDuplicates(_ playlistID: UUID) -> PlaylistDuplicateScan? {
        guard let playlist = playlists.first(where: { $0.id == playlistID }), playlist.trackIDs.count <= PlaylistPossibleDuplicates.maximumTracks else { return nil }
        let available = localIndex.unique
        let items = playlist.trackIDs.compactMap { id -> PlaylistDuplicateItem? in
            guard let track = available[id] else { return nil }
            return PlaylistDuplicateItem(id: id, title: displayTitle(track), artist: effectiveArtist(track))
        }
        return PlaylistPossibleDuplicates.scan(playlistID: playlistID, ids: playlist.trackIDs, items: items)
    }

    func applyPossibleDuplicateRemoval(_ plan: PlaylistDuplicateRemoval) -> Bool {
        guard PlaylistPossibleDuplicates.stillValid(plan, current: playlistPossibleDuplicates(plan.scan.playlistID)) else { return false }
        let ids = plan.scan.playlistIDs.filter { plan.selected.contains($0) }
        guard let result = removeManyFromPlaylist(ids, playlistID: plan.scan.playlistID) else { return false }
        return result.removed == ids.count && result.skipped == 0 && result.overLimit == 0
    }

    func applyReviewedPlaylistRemoval(_ review: PlaylistReviewedRemoval) -> Bool {
        guard let playlist = playlists.first(where: { $0.id == review.playlistID }),
              review.isValid(playlistID: playlist.id, current: playlist.trackIDs) else { return false }
        let ordered = review.before.filter { review.selected.contains($0) }
        guard let result = removeManyFromPlaylist(ordered, playlistID: review.playlistID) else { return false }
        return result.result == review.result && result.removed == review.selected.count && result.skipped == 0 && result.overLimit == 0
    }

    func removeManyFromPlaylist(_ ids: [String], playlistID: UUID) -> PlaylistRemovePlan? {
        guard let index = playlists.firstIndex(where: { $0.id == playlistID }) else { return nil }
        let plan = PlaylistPolicy.planRemove(existing: playlists[index].trackIDs, candidates: ids)
        guard plan.removed > 0 else { return plan }
        var updated = playlists
        updated[index].trackIDs = plan.result
        guard let data = try? JSONEncoder().encode(updated) else { return nil }
        let undo = PlaylistRemovalUndo(playlistID: playlistID, before: playlists[index].trackIDs, expected: plan.result)
        UserDefaults.standard.set(data, forKey: "onye.playlists")
        playlists = updated
        playlistRemovalUndo = undo
        return plan
    }

    func undoPlaylistRemoval(_ playlistID: UUID) -> PlaylistRemovalUndoResult {
        guard let undo = playlistRemovalUndo, undo.playlistID == playlistID,
              let index = playlists.firstIndex(where: { $0.id == playlistID }) else { return .unavailable }
        guard let original = undo.restoredIDs(current: playlists[index].trackIDs) else {
            playlistRemovalUndo = nil
            return .conflict
        }
        var updated = playlists
        updated[index].trackIDs = original
        guard let data = try? JSONEncoder().encode(updated) else { return .encodingFailed }
        UserDefaults.standard.set(data, forKey: "onye.playlists")
        playlists = updated
        playlistRemovalUndo = nil
        return .restored
    }

    func remove(_ track: Track, from playlistID: UUID) {
        guard let index = playlists.firstIndex(where: { $0.id == playlistID }) else { return }
        playlists[index].trackIDs.removeAll { $0 == track.id }
        savePlaylists()
    }

    func playlistTracks(_ id: UUID) -> [Track] {
        guard let playlist = playlists.first(where: { $0.id == id }) else { return [] }
        let byID = localIndex.unique
        return playlist.trackIDs.compactMap { byID[$0] }
    }

    func isFavorite(_ track: Track) -> Bool {
        if let key = track.serverFavoriteKey { return serverFavorites.contains(key) }
        return favorites.contains(track.id)
    }

    func setServerFavorite(_ key: String, value: Bool) {
        if value { serverFavorites.insert(key) } else { serverFavorites.remove(key) }
    }

    func setServerFavorites(_ updates: [(String, Bool)]) {
        var updated = serverFavorites
        for (key, value) in updates {
            if value { updated.insert(key) } else { updated.remove(key) }
        }
        serverFavorites = updated
    }

    @discardableResult
    func setLocalFavorites(_ ids: [String], favorite: Bool) -> FavoriteBatchPlan {
        let plan = FavoriteBatchPolicy.apply(existing: favorites, candidates: ids,
            available: localIndex.available, favorite: favorite)
        favorites = plan.result
        UserDefaults.standard.set(Array(favorites), forKey: "onye.favorites")
        return plan
    }

    func toggleFavorite(_ track: Track) {
        if let key = track.serverFavoriteKey {
            guard !updatingServerFavorites.contains(key) else { return }
            let newValue = !serverFavorites.contains(key)
            guard let url = newValue ? track.starURL : track.unstarURL else {
                errorMessage = "Không thể cập nhật yêu thích trên máy chủ."
                return
            }
            updatingServerFavorites.insert(key)
            Task { [weak self] in
                defer { self?.updatingServerFavorites.remove(key) }
                do {
                    try await RemoteFavoriteClient.update(url: url)
                    self?.setServerFavorite(key, value: newValue)
                } catch {
                    // Không hiện URL từ lỗi mạng vì có token.
                    self?.errorMessage = "Không thể cập nhật yêu thích trên máy chủ."
                }
            }
            return
        }
        guard track.stableID == nil else {
            errorMessage = "Không có thông tin yêu thích cho bài từ máy chủ."; return
        }
        guard localIndex.matches(track) else { errorMessage = "Bài đã thay đổi hoặc có tên tệp trùng; không cập nhật yêu thích."; return }
        let plan = setLocalFavorites([track.id], favorite: !favorites.contains(track.id))
        if plan.unavailable > 0 || plan.overLimit > 0 { errorMessage = "Không thể cập nhật yêu thích: bài không còn trên máy hoặc đã đạt giới hạn." }
    }

    func setReplayGainMode(_ mode: ReplayGainMode) {
        if mode != replayGainMode && isPlaying { pause() }
        replayGainMode = mode
        UserDefaults.standard.set(mode.rawValue, forKey: "onye.replayGainMode")
        refreshSleepFade()
    }

    func setUseServerReplayGain(_ enabled: Bool) {
        guard enabled != useServerReplayGain else { return }
        if isPlaying { pause() }
        useServerReplayGain = enabled
        if let current = current, current.stableID != nil { activeServerReplayGain = metadata[current.id]?.replayGain ?? ReplayGainTags() }
        UserDefaults.standard.set(enabled, forKey: "onye.replayGain.serverOptIn")
        refreshSleepFade()
    }

    private func captureLocalReplayGain(_ track: Track) {
        guard track.stableID == nil else { return }
        activeLocalReplayGain.capture(source: metadata[track.id]?.replayGain ?? ReplayGainTags(),
                                      custom: userOverride(for: track)?.replayGain)
    }

    func effectiveReplayGain(_ track: Track) -> ReplayGainTags {
        if track.stableID != nil {
            guard useServerReplayGain, track.stableID?.hasPrefix("subsonic:") == true else { return ReplayGainTags() }
            if current?.id == track.id { return activeServerReplayGain }
            return metadata[track.id]?.replayGain ?? ReplayGainTags()
        }
        if current?.id == track.id { return activeLocalReplayGain.tags }
        let tags = metadata[track.id]?.replayGain ?? ReplayGainTags()
        return userOverride(for: track)?.replayGain?.applied(to: tags) ?? tags
    }

    var currentReplayGainMultiplier: Float {
        guard let current = current else { return 1 }
        return effectiveReplayGain(current).multiplier(mode: replayGainMode)
    }

    func setPlayerVolume(_ percent: Int) {
        playerVolumePercent = PlayerVolumePolicy.percentage(percent)
        UserDefaults.standard.set(playerVolumePercent, forKey: "onye.player.volumePercent")
        refreshSleepFade()
    }

    private func refreshSleepFade() {
        let remaining = SleepFadeRules.remaining(timerRemaining: sleepEnd?.timeIntervalSinceNow,
                                                  sleepAfterTrack: sleepAfterTrack, duration: duration,
                                                  position: position, loopingSection: abRange != nil)
        player?.volume = PlayerVolumePolicy.combined(userPercent: playerVolumePercent, replayGain: currentReplayGainMultiplier,
                                                     fade: SleepFadeRules.volume(enabled: sleepFadeEnabled, remaining: remaining))
    }

    func enforceSleepDeadline() {
        guard let end = sleepEnd, Date() >= end else { return }
        pause()
        cancelSleepTimer()
    }

    func cancelSleepTimer() {
        sleepTimer?.invalidate()
        sleepTimer = nil
        sleepTimerID = nil
        sleepEnd = nil
        sleepTracksRemaining = nil
        refreshSleepFade()
    }

    func sleepAfter(minutes: Int) {
        guard let seconds = SleepTimerPolicy.seconds(minutes: minutes) else { return }
        _ = sleepUntil(Date().addingTimeInterval(seconds))
    }

    @discardableResult func sleepUntil(_ deadline: Date) -> Bool {
        let now = Date()
        guard SleepTimerPolicy.validDeadline(deadline, now: now) else { return false }
        cancelSleepTimer()
        sleepEnd = deadline
        let timerID = UUID()
        sleepTimerID = timerID
        refreshSleepFade()
        scheduleSleepTimer(id: timerID, deadline: deadline)
        return true
    }

    private func scheduleSleepTimer(id: UUID, deadline: Date) {
        let interval = max(0.1, deadline.timeIntervalSinceNow)
        sleepTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: false) { [weak self] _ in
            Task { @MainActor in
                guard let self = self, self.sleepTimerID == id, self.sleepEnd == deadline else { return }
                if Date() >= deadline { self.enforceSleepDeadline() }
                else { self.scheduleSleepTimer(id: id, deadline: deadline) }
            }
        }
    }

    func sleepAfterTracks(_ count: Int) {
        guard current != nil, (1...SleepTimerPolicy.maximumTracks).contains(count) else { return }
        cancelSleepTimer()
        sleepTracksRemaining = count
        refreshSleepFade()
    }

    func sleepAtEndOfTrack() { sleepAfterTracks(1) }

    func cycleRepeat() { repeatMode = (repeatMode + 1) % 3; saveSession() }
    func toggleShuffle() {
        shuffle.toggle()
        if let current = current { shuffleNavigator.reset(queue: queue.map(\.id), current: current.id) }
        saveSession()
    }

    private func trackFinished() {
        flushListenEventDuration(force: true)
        // Một thông báo kết thúc đến muộn trong lúc seek không được tự chuyển bài.
        guard isPlaying, !interruptionState.active,
              PlaybackStateRules.canCapturePosition(restorationPending: restorationSeekID != nil, bookmarkPending: bookmarkSeekID != nil, loopPending: abSeekID != nil) else { return }
        if let remaining = sleepTracksRemaining {
            if let next = SleepTimerPolicy.afterNaturalEnd(remaining: remaining) {
                sleepTracksRemaining = next
            } else {
                pause()
                cancelSleepTimer()
                return
            }
        }
        if abRange != nil, isPlaying, let player = player, let item = player.currentItem {
            loopAB(on: player, item: item, restartAtEnd: true)
            return
        }
        if repeatMode == 2, let current = current { start(current) } else { next() }
    }

    func next() {
        guard let current = current, let index = queue.firstIndex(where: { $0.id == current.id }) else {
            pause()
            return
        }
        if shuffle {
            if let id = shuffleNavigator.next(queue: queue.map(\.id), current: current.id, repeatAll: repeatMode == 1),
               let selected = queue.first(where: { $0.id == id }) { start(selected); return }
        } else if index + 1 < queue.count {
            start(queue[index + 1]); return
        } else if repeatMode == 1, let first = queue.first {
            start(first); return
        }
        pause()
    }

    /// Thêm bài hoặc chuyển bài đã có, không tạo bản sao ID trong hàng đợi.
    @discardableResult
    func enqueue(_ track: Track, playNext: Bool) -> Bool {
        guard let current = current else { errorMessage = "Cần có bài đang phát trong hàng đợi."; return false }
        var resolved = track
        if track.stableID == nil {
            let matches = tracks.filter { $0.id == track.id && $0.stableID == nil }
            guard matches.count == 1, let item = matches.first else {
                errorMessage = "Bài không còn trong thư viện hoặc định danh cục bộ không duy nhất."; return false
            }
            resolved = item
        }
        if let existing = queue.first(where: { $0.id == track.id }),
           (existing.stableID == nil) != (track.stableID == nil) {
            errorMessage = "Không thêm được bài vì định danh trùng với bài từ nguồn khác."
            return false
        }
        guard let ids = QueueRules.placing(track.id, in: queue.map(\.id), current: current.id, next: playNext) else {
            errorMessage = track.id == current.id ? "Bài này đang phát." : "Hàng đợi không hợp lệ hoặc đã đạt giới hạn 50.000 bài."
            return false
        }
        var available: [String: Track] = [:]
        for item in queue { available[item.id] = item }
        available[track.id] = resolved
        queue = ids.compactMap { available[$0] }
        if shuffle {
            if playNext { shuffleNavigator.prioritize(track.id, queue: ids, current: current.id) }
            else { shuffleNavigator.enqueueLast(track.id, queue: ids, current: current.id) }
        }
        saveSession()
        return true
    }

    func enqueueCollection(_ collection: [Track], playNext: Bool) -> QueueBatchPlan? {
        guard let current = current else { return nil }
        let localTracks = tracks.filter { $0.stableID == nil }
        let candidatePlan = QueueLocalCandidates.plan(collection.map { QueueLocalCandidate(id: $0.id, isLocal: $0.stableID == nil, matchesSnapshot: localIndex.matches($0)) },
            localLibraryIDs: localTracks.map(\.id), remoteQueueIDs: Set(queue.filter { $0.stableID != nil }.map(\.id)))
        guard let raw = QueueRules.placingMany(candidatePlan.ids, in: queue.map(\.id), current: current.id, next: playNext) else { return nil }
        let plan = QueueBatchPlan(result: raw.result, accepted: raw.accepted,
                                  skipped: raw.skipped + candidatePlan.skipped,
                                  overLimit: raw.overLimit + candidatePlan.beyondBatch)
        guard !plan.accepted.isEmpty else { return plan }
        // Lấy Track hiện tại trong thư viện thay vì dùng object cũ từ màn hình đã mở.
        let accepted = Set(plan.accepted)
        var available: [String: Track] = [:]
        for item in queue { available[item.id] = item }
        for item in localTracks where accepted.contains(item.id) { available[item.id] = item }
        guard plan.result.allSatisfy({ available[$0] != nil }) else { return nil }
        queue = plan.result.compactMap { available[$0] }
        if shuffle {
            if playNext { shuffleNavigator.prioritizeMany(plan.accepted, queue: plan.result, current: current.id) }
            else { shuffleNavigator.enqueueLastMany(plan.accepted, queue: plan.result, current: current.id) }
        }
        saveSession()
        return plan
    }

    func enqueueServerCollection(_ collection: [Track], playNext: Bool) -> QueueBatchPlan? {
        guard let current = current else { return nil }
        let localIDs = Set(queue.filter { $0.stableID == nil }.map(\.id))
        let candidates = collection.filter { $0.stableID?.hasPrefix("subsonic:") == true && !localIDs.contains($0.id) }
        guard let rawPlan = QueueRules.placingMany(candidates.map(\.id), in: queue.map(\.id), current: current.id, next: playNext) else { return nil }
        let plan = rawPlan.includingFilteredOut(collection.count - candidates.count)
        var available: [String: Track] = [:]
        for item in queue { available[item.id] = item }
        let accepted = Set(plan.accepted)
        for item in candidates where accepted.contains(item.id) { available[item.id] = item }
        queue = plan.result.compactMap { available[$0] }
        if shuffle {
            if playNext { shuffleNavigator.prioritizeMany(plan.accepted, queue: plan.result, current: current.id) }
            else { shuffleNavigator.enqueueLastMany(plan.accepted, queue: plan.result, current: current.id) }
        }
        saveSession()
        return plan
    }

    func playQueued(_ track: Track) {
        guard queue.contains(where: { $0.id == track.id }) else { return }
        shuffleNavigator.reset(queue: queue.map(\.id), current: track.id)
        start(track)
    }

    func makeUpcomingQueueSort(_ order: QueueSortOrder) -> QueueSortPlan? {
        guard !shuffle, let current = current else { return nil }
        let keys = queue.map { track in
            LibrarySortKey(id: track.id, filename: track.stableID == nil ? track.id : "",
                           title: displayTitle(track), artist: effectiveArtist(track), album: effectiveAlbum(track))
        }
        return QueueSortPolicy.plan(keys: keys, current: current.id, order: order)
    }

    func applyUpcomingQueueOrder(expected: [String], proposed: [String], currentID: String, expectedRevision: QueueRevision) -> Bool {
        guard queueRevision.matches(expectedRevision) else { return false }
        let ids = queue.map(\.id)
        guard QueueSortPolicy.mayApply(expected: expected, proposed: proposed, current: currentID,
                                       actual: ids, actualCurrent: current?.id, shuffle: shuffle) else { return false }
        guard let items = LibraryIdentityIndex.exact(queue, id: { $0.id }) else { return false }
        let reordered = proposed.compactMap { items[$0] }
        guard reordered.count == queue.count else { return false }
        queue = reordered
        saveSession()
        return true
    }

    func moveQueue(from source: IndexSet, to destination: Int) {
        guard QueueRules.canMove(count: queue.count, source: source, destination: destination) else { return }
        queue.move(fromOffsets: source, toOffset: destination)
        saveSession()
    }

    func applyQueueBatchMove(_ plan: QueueBatchMovePlan, expectedRevision: QueueRevision) -> Bool {
        guard queueRevision.matches(expectedRevision), QueueBatchMove.canApply(plan, queue: queue.map(\.id), current: current?.id, shuffle: shuffle) else { return false }
        guard let items = LibraryIdentityIndex.exact(queue, id: { $0.id }) else { return false }
        let moved = plan.result.compactMap { items[$0] }
        guard moved.count == queue.count else { return false }
        queue = moved
        if shuffle {
            if plan.next { shuffleNavigator.prioritizeMany(plan.chosen, queue: plan.result, current: plan.current) }
            else { shuffleNavigator.enqueueLastMany(plan.chosen, queue: plan.result, current: plan.current) }
        }
        saveSession()
        return true
    }

    func undoQueueBatchMove(_ plan: QueueBatchMovePlan, expectedRevision: QueueRevision) -> Bool {
        guard queueRevision.matches(expectedRevision), QueueBatchMove.canUndo(plan, queue: queue.map(\.id), current: current?.id, shuffle: shuffle) else { return false }
        guard let items = LibraryIdentityIndex.exact(queue, id: { $0.id }) else { return false }
        let restored = plan.original.compactMap { items[$0] }
        guard restored.count == queue.count else { return false }
        queue = restored
        saveSession()
        return true
    }

    func applyQueueBatchRemoval(_ plan: QueueBatchRemovalPlan, expectedRevision: QueueRevision) -> QueueBatchRemovalUndo? {
        guard queueRevision.matches(expectedRevision), QueueBatchRemoval.canApply(plan, queue: queue.map(\.id), current: current?.id) else { return nil }
        let removed = queue.filter { plan.removal.contains($0.id) }
        removeQueueItems(ids: plan.removal)
        return QueueBatchRemovalUndo(original: plan.original, after: queue.map(\.id), current: plan.current, removedTracks: removed)
    }

    func undoQueueBatchRemoval(_ undo: QueueBatchRemovalUndo, expectedRevision: QueueRevision) -> Bool {
        guard queueRevision.matches(expectedRevision), QueueBatchRemoval.canUndo(original: undo.original, after: undo.after, removed: undo.removedTracks.map(\.id),
                                        current: undo.current, actual: queue.map(\.id), actualCurrent: current?.id, shuffle: shuffle) else { return false }
        guard var items = LibraryIdentityIndex.exact(queue, id: { $0.id }) else { return false }
        let localTracks = Dictionary(grouping: tracks.filter { $0.stableID == nil }, by: { $0.id })
        for item in undo.removedTracks {
            if item.stableID == nil {
                guard let matches = localTracks[item.id], matches.count == 1, let local = matches.first, local.url == item.url,
                      let values = try? local.url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]),
                      values.isRegularFile == true, values.isSymbolicLink != true else { return false }
                items[item.id] = local
            } else { items[item.id] = item }
        }
        let restored = undo.original.compactMap { items[$0] }
        guard restored.count == undo.original.count else { return false }
        queue = restored
        saveSession()
        return true
    }

    func removeQueueItems(ids: Set<String>) {
        let offsets = QueueRules.removalOffsets(ids: ids, current: current?.id, queue: queue.map(\.id))
        guard !offsets.isEmpty else { return }
        removeFromQueue(at: offsets)
    }

    func removeFromQueue(at offsets: IndexSet) {
        let currentID = current?.id
        for index in offsets.sorted(by: >) where queue.indices.contains(index) {
            // Giữ bài đang phát trong hàng đợi để nút Tiếp vẫn có mốc.
            if queue[index].id != currentID { queue.remove(at: index) }
        }
        saveSession()
    }

    /// Xóa các mục khác khỏi hàng đợi, giữ nguyên bài đang phát và không xóa tệp.
    func clearQueueKeepingCurrent() {
        guard let current = current else { return }
        queue = [current]
        shuffleNavigator.reset(queue: [current.id], current: current.id)
        saveSession()
    }

    func previous() {
        guard let current = current, let index = queue.firstIndex(where: { $0.id == current.id }) else { return }
        if position > 3 { seek(to: 0); return }
        if shuffle {
            if let id = shuffleNavigator.previous(current: current.id, queue: queue.map(\.id)),
               let previous = queue.first(where: { $0.id == id }) { start(previous) }
        } else if index > 0 { start(queue[index - 1]) }
    }

}

struct LibraryView: View {
    var showLegacyMiniPlayer: Bool = true
    var onOpenPlayer: (() -> Void)? = nil
    @EnvironmentObject var library: LocalLibrary
    @State private var importing = false
    @State private var importingFolder = false
    @State private var confirmFolderImport = false
    @State private var importFolderLyrics = false
    @State private var search = ""
    @State private var showPlayer = false
    @State private var onlyFavorites = false
    @State private var onlyDownloaded = false
    @State private var listenFilter = LocalListenFilter.all
    @State private var showAbout = false
    @State private var showOfflineStorage = false
    @State private var showDuplicates = false
    @State private var showBookmarks = false
    @AppStorage("onye.library.sort") private var sortName = LibrarySort.filename.rawValue
    @AppStorage("onye.import.renameDuplicates") private var renameDuplicates = false
    @State private var showPlaylists = false
    @State private var showAlbums = false
    @State private var showArtists = false
    @State private var showGenres = false
    @State private var showRecent = false
    @State private var showMostPlayed = false
    @State private var showRecentlyAdded = false
    @State private var showAlphabeticalSongs = false
    @State private var showLastRecordedListens = false
    @State private var showListenEvents = false
    @State private var showRecentSearchTracks = false
    @State private var showSmartCollection = false
    @State private var showSessionManager = false
    @State private var showBatchLibrary = false
    @State private var showBackup = false
    @State private var showServer = false
    @State private var trackToDelete: AudioDeletionDraft?
    @State private var trackToEdit: Track?
    @State private var audioShare: AudioShareDraft?
    private var filtered: [Track] {
        library.filteredTracks(query: search, favoritesOnly: onlyFavorites, downloadedOnly: onlyDownloaded,
                               sort: LibrarySort(rawValue: sortName) ?? .filename, listenFilter: listenFilter)
    }
    var body: some View {
        NavigationStack {
            Group {
                if library.tracks.isEmpty {
                    VStack(spacing: 14) {
                        Image(systemName: "music.note.list").font(.system(size: 44)).foregroundStyle(.purple)
                        Text("Thư viện của bạn").font(.title2.bold())
                        Text("Thêm tệp âm thanh từ ứng dụng Tệp để bắt đầu.").foregroundStyle(.secondary).multilineTextAlignment(.center)
                        Button(library.isImporting ? "Đang thêm…" : "Thêm nhạc") { importing = true }
                            .buttonStyle(.borderedProminent).tint(.purple).disabled(library.isImporting)
                    }.padding()
                } else {
                    List(filtered) { track in
                        Button { library.rememberSearchTrack(track, query: search); library.play(track, in: filtered); if let open = onOpenPlayer { open() } else { showPlayer = true } } label: {
                            HStack(spacing: 14) {
                                CoverThumbnail(image: library.artwork(for: track.id), size: 42)
                                    .onAppear { library.ensureLocalArtwork(for: track) }
                                VStack(alignment: .leading) {
                                    Text(library.displayTitle(track)).foregroundStyle(.primary).lineLimit(1)
                                    Text(library.displayArtist(track)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                }
                                Spacer()
                                if library.current?.id == track.id { Image(systemName: "waveform").foregroundStyle(.purple) }
                            }
                        }
                        .contextMenu {
                            Button { trackToEdit = track } label: { Label("Sửa thông tin trong Onye", systemImage: "pencil") }
                            Button { _ = library.refreshLocalMetadata(ids: [track.id]) } label: { Label("Đọc lại thông tin từ tệp", systemImage: "arrow.clockwise") }
                            Button { audioShare = library.shareAudio(track) } label: { Label("Chia sẻ tệp nhạc", systemImage: "square.and.arrow.up") }
                            Button { library.enqueue(track, playNext: true) } label: {
                                Label("Phát tiếp theo", systemImage: "text.line.first.and.arrowtriangle.forward")
                            }.disabled(library.current == nil || library.current?.id == track.id)
                            Button { library.enqueue(track, playNext: false) } label: {
                                Label("Thêm vào cuối hàng đợi", systemImage: "text.badge.plus")
                            }.disabled(library.current == nil || library.current?.id == track.id)
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) { trackToDelete = library.audioDeletionDraft(track) } label: { Label("Xóa", systemImage: "trash") }
                        }
                    }.listStyle(.plain).searchable(text: $search, prompt: "Tìm nhạc trong máy")
                        .overlay {
                            if filtered.isEmpty { Text("Không tìm thấy bài hát").foregroundStyle(.secondary) }
                        }
                }
            }
            .navigationTitle("Thư viện")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Menu {
                        Button("Phát các bài đang hiện") { library.playCollection(filtered, shuffled: false); if let open = onOpenPlayer { open() } else { showPlayer = true } }.disabled(filtered.isEmpty)
                        Button("Phát ngẫu nhiên các bài đang hiện") { library.playCollection(filtered, shuffled: true); if let open = onOpenPlayer { open() } else { showPlayer = true } }.disabled(filtered.isEmpty)
                        Divider()
                        Toggle("Chỉ hiện yêu thích", isOn: $onlyFavorites)
                        Toggle("Chỉ hiện bài đã tải", isOn: $onlyDownloaded)
                        Picker("Lọc theo lượt nghe cục bộ", selection: $listenFilter) {
                            ForEach(LocalListenFilter.allCases) { option in Text(option.rawValue).tag(option) }
                        }
                        Button("Làm mới thư viện") { library.manuallyRefreshLibrary() }
                            .disabled(library.isImporting || library.isDownloading || library.isBulkDownloading)
                        Button("Giới thiệu và ghi công") { showAbout = true }
                        Button("Quản lý bản tải") { showOfflineStorage = true }
                        Button("Kiểm tra tệp trùng") { showDuplicates = true }
                        Button("Dấu vị trí") { showBookmarks = true }
                        Button("Bài nghe nhiều trên máy") { showMostPlayed = true }
                        Button("Nhạc mới thêm") { showRecentlyAdded = true }
                        Button("Bài hát theo chữ") { showAlphabeticalSongs = true }
                        Button("Lượt nghe ghi gần nhất") { showLastRecordedListens = true }
                        Button("Lịch sử lượt nghe tùy chọn") { showListenEvents = true }
                        Button("Đã mở khi tìm") { showRecentSearchTracks = true }
                        Button("Danh sách động") { showSmartCollection = true }
                        Button("Phiên phát cục bộ đã lưu") { showSessionManager = true }
                        Button("Chọn nhiều bài trên máy") { showBatchLibrary = true }
                        Toggle("Tự đổi tên tệp trùng khi nhập", isOn: $renameDuplicates)
                        Picker("Sắp xếp", selection: $sortName) {
                            ForEach(LibrarySort.allCases) { order in Text(order.label).tag(order.rawValue) }
                        }
                    } label: { Image(systemName: "line.3.horizontal.decrease.circle") }
                        .accessibilityLabel("Lọc và sắp xếp thư viện")
                }
                ToolbarItemGroup(placement: .navigationBarTrailing) {
                    Button { showBackup = true } label: { Image(systemName: "archivebox") }
                        .accessibilityLabel("Sao lưu thư viện")
                    Button { showRecent = true } label: { Image(systemName: "clock.arrow.circlepath") }
                        .accessibilityLabel("Phát gần đây")
                    Button { showServer = true } label: { Image(systemName: "network") }
                        .accessibilityLabel("Máy chủ nhạc")
                    Menu {
                        Button("Album trên máy") { showAlbums = true }
                        Button("Nghệ sĩ trên máy") { showArtists = true }
                        Button("Thể loại trên máy") { showGenres = true }
                    } label: { Image(systemName: "square.stack") }
                        .accessibilityLabel("Duyệt album, nghệ sĩ và thể loại")
                    Button { showPlaylists = true } label: { Image(systemName: "music.note.list") }
                        .accessibilityLabel("Playlist")
                    Menu {
                        Button("Chọn tệp nhạc") { importing = true }
                        Button("Nhập từ thư mục") { confirmFolderImport = true }
                    } label: {
                        if library.isImporting { ProgressView() } else { Image(systemName: "plus") }
                    }.disabled(library.isImporting).accessibilityLabel("Nhập nhạc")
                }
            }
            .safeAreaInset(edge: .top) {
                if library.isImporting {
                    HStack {
                        ProgressView()
                        Text(library.importStatus).font(.caption)
                        Spacer()
                        Button("Dừng") { library.cancelImport() }
                    }.padding(10).background(.ultraThinMaterial)
                }
            }
            .safeAreaInset(edge: .bottom) {
                if showLegacyMiniPlayer {
                    if let current = library.current {
                        HStack {
                            Button { showPlayer = true } label: {
                                HStack { Image(systemName: "music.note"); Text(library.displayTitle(current)).lineLimit(1); Spacer() }
                            }.foregroundStyle(.primary)
                            Button { library.toggle() } label: { Image(systemName: library.isPlaying ? "pause.fill" : "play.fill") }
                        }.padding().background(.ultraThinMaterial)
                    }
                } else {
                    Color.clear.frame(height: library.current == nil ? 76 : 146)
                }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.audio], allowsMultipleSelection: true) { result in
                switch result {
                case .success(let urls): library.importFiles(urls, renameDuplicates: renameDuplicates)
                case .failure(let error): library.errorMessage = error.localizedDescription
                }
            }
            .confirmationDialog("Nhập nhạc từ thư mục?", isPresented: $confirmFolderImport, titleVisibility: .visible) {
                Button("Chỉ nhập nhạc") { importFolderLyrics = false; importingFolder = true }
                Button("Nhập nhạc và lời LRC/TXT đi kèm") { importFolderLyrics = true; importingFolder = true }
                Button("Hủy", role: .cancel) { }
            } message: {
                Text("Onye sẽ quét thư mục và thư mục con, rồi sao chép tối đa 1.000 tệp âm thanh có đuôi được hỗ trợ. Có thể dùng nhiều dung lượng và tải dữ liệu iCloud. Nếu chọn nhập lời, chỉ ghép một tệp .lrc hoặc .txt cùng thư mục, cùng tên gốc và không mơ hồ; không ghi đè lời đã có.")
            }
            .fileImporter(isPresented: $importingFolder, allowedContentTypes: [.folder], allowsMultipleSelection: false) { result in
                switch result {
                case .success(let urls):
                    if let folder = urls.first { library.importFolder(folder, renameDuplicates: renameDuplicates, includeLyrics: importFolderLyrics) }
                case .failure(let error): library.errorMessage = error.localizedDescription
                }
            }
            .confirmationDialog("Xóa bài hát?", isPresented: Binding(get: { trackToDelete != nil }, set: { if !$0 { trackToDelete = nil } }), titleVisibility: .visible) {
                if let draft = trackToDelete {
                    Button("Xóa tệp, giữ playlist và thông tin", role: .destructive) { library.deleteImportedTrack(draft, mode: .fileOnly); trackToDelete = nil }
                    Button("Xóa tệp và dữ liệu liên quan", role: .destructive) { library.deleteImportedTrack(draft, mode: .fileAndAssociatedData); trackToDelete = nil }
                }
                Button("Hủy", role: .cancel) { trackToDelete = nil }
            } message: {
                if let draft = trackToDelete {
                    Text("\(library.displayTitle(draft.track)) · \(draft.snapshot.url.lastPathComponent) · \(ByteCountFormatter.string(fromByteCount: Int64(draft.snapshot.size), countStyle: .file)). " + AudioDeletionImpactPolicy.description(draft.impact) + " Cả hai lựa chọn xóa tệp và gỡ khỏi hàng đợi, không thể hoàn tác. Giữ thông tin để lại playlist, lời, dấu và thống kê theo tên tệp; xóa toàn bộ sẽ gỡ chúng. Thông tin bản tải bị xóa trong cả hai trường hợp. Nhập lại đúng tên có thể liên kết với dữ liệu cũ, kể cả khi nội dung là bài khác.")
                }
            }
            .sheet(isPresented: $showAbout) { AboutOnyeView() }
            .sheet(item: $trackToEdit) { track in TrackOverrideEditor(track: track).environmentObject(library) }
            .sheet(item: $audioShare) { draft in AudioShareSheet(url: draft.url) }
            .sheet(isPresented: $showPlayer) { PlayerView().environmentObject(library) }
            .sheet(isPresented: $showPlaylists) { PlaylistListView().environmentObject(library) }
            .sheet(isPresented: $showSmartCollection) { SmartCollectionView().environmentObject(library) }
            .sheet(isPresented: $showSessionManager) { SavedSessionView().environmentObject(library) }
            .sheet(isPresented: $showAlbums) { LocalAlbumsView().environmentObject(library) }
            .sheet(isPresented: $showArtists) { LocalArtistsView().environmentObject(library) }
            .sheet(isPresented: $showGenres) { LocalGenresView().environmentObject(library) }
            .sheet(isPresented: $showOfflineStorage) { OfflineStorageView().environmentObject(library) }
            .sheet(isPresented: $showDuplicates) { DuplicateAudioView().environmentObject(library) }
            .sheet(isPresented: $showBookmarks) { LocalBookmarksView().environmentObject(library) }
            .sheet(isPresented: $showRecent) { RecentTracksView().environmentObject(library) }
            .sheet(isPresented: $showMostPlayed) { MostPlayedView().environmentObject(library) }
            .sheet(isPresented: $showRecentlyAdded) { RecentlyAddedView().environmentObject(library) }
            .sheet(isPresented: $showAlphabeticalSongs) { AlphabeticalSongsView().environmentObject(library) }
            .sheet(isPresented: $showLastRecordedListens) { LastRecordedListensView().environmentObject(library) }
            .sheet(isPresented: $showListenEvents) { LocalListenEventsView().environmentObject(library) }
            .sheet(isPresented: $showRecentSearchTracks) { RecentSearchTracksView().environmentObject(library) }
            .sheet(isPresented: $showBatchLibrary) { LibraryBatchView().environmentObject(library) }
            .sheet(isPresented: $showBackup) { LibraryBackupView().environmentObject(library) }
            .sheet(isPresented: $showServer) { SubsonicSearchView().environmentObject(library) }
            .alert("Kết quả nhập nhạc", isPresented: Binding(get: { library.importSummary != nil }, set: { if !$0 { library.importSummary = nil } })) {
                Button("Đóng", role: .cancel) { library.importSummary = nil }
            } message: { Text(library.importSummary ?? "") }
            .alert("Lỗi", isPresented: Binding(get: { library.errorMessage != nil }, set: { if !$0 { library.errorMessage = nil } })) {
                Button("Đóng", role: .cancel) { library.errorMessage = nil }
            } message: { Text(library.errorMessage ?? "") }
        }
        .tint(.purple)
    }
}

private func timeText(_ value: Double) -> String {
    guard value.isFinite && value >= 0 else { return "0:00" }
    let seconds = Int(min(value, Double(Int32.max)))
    return String(format: "%d:%02d", seconds / 60, seconds % 60)
}

enum PlayerLook: String, CaseIterable, Identifiable {
    case mochy = "Mochy"
    case pop = "Pop"
    case neon = "Neon"
    case midnight = "Midnight"
    case forest = "Forest"
    case sunset = "Sunset"
    case monochrome = "Monochrome"
    var id: String { rawValue }
    var colors: [Color] {
        switch self {
        case .mochy: return [.purple, .pink.opacity(0.65)]
        case .pop: return [Color(red: 0.85, green: 0.56, blue: 0.86), Color(red: 0.96, green: 0.78, blue: 0.89)]
        case .neon: return [.purple, .pink]
        case .midnight: return [Color(red: 0.08, green: 0.15, blue: 0.34), .blue.opacity(0.7)]
        case .forest: return [Color(red: 0.08, green: 0.28, blue: 0.19), .green.opacity(0.65)]
        case .sunset: return [.orange, .pink.opacity(0.8)]
        case .monochrome: return [.black, .gray]
        }
    }
    var accent: Color {
        switch self {
        case .mochy, .neon: return .purple
        case .pop: return .pink
        case .midnight: return .blue
        case .forest: return .green
        case .sunset: return .orange
        case .monochrome: return .gray
        }
    }
}

struct PlayerView: View {
    @EnvironmentObject var library: LocalLibrary
    @Environment(\.dismiss) var dismiss
    @State private var showSleepTimer = false
    @State private var showPlayerVolume = false
    @State private var confirmServerReplayGain = false
    @State private var bookmarkStatus: String?
    @State private var confirmBookmarkOverwrite = false
    @State private var pendingBookmarkTrackID: String?
    @State private var showABRepeat = false
    @State private var audioShare: AudioShareDraft?
    @State private var showQueue = false
    @State private var queueQuery = ""
    @State private var showQueueSave = false
    @State private var showQueueSort = false
    @State private var showQueueBatchRemoval = false
    @State private var confirmClearQueue = false
    @State private var showAddToPlaylist = false
    @State private var showLyrics = false
    @State private var showTrackInfo = false
    @State private var isScrubbing = false
    @State private var scrubPosition: Double = 0
    @AppStorage("onye.player.look") private var lookName = PlayerLook.mochy.rawValue
    @State private var coverRound = false
    private var look: PlayerLook { PlayerLook(rawValue: lookName) ?? .mochy }
    private var coverPreferenceKey: String { "onye.player.round." + look.rawValue }
    var body: some View {
        NavigationStack {
            VStack(spacing: 32) {
                Spacer()
                Group {
                    if let id = library.current?.id, let image = library.artwork(for: id) {
                        Image(uiImage: image).resizable().scaledToFill()
                    } else {
                        Image(systemName: "music.note")
                            .font(.system(size: 90)).foregroundStyle(.white.opacity(0.8))
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(LinearGradient(colors: look.colors, startPoint: .topLeading, endPoint: .bottomTrailing))
                    }
                }.frame(maxWidth: .infinity).aspectRatio(1, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: coverRound ? 180 : 28))
                VStack(alignment: .leading, spacing: 6) {
                    Text(library.current.map { library.displayTitle($0) } ?? "Chưa có bài hát").font(.title2.bold()).lineLimit(2)
                    Text(library.current.map { library.displayArtist($0) } ?? "Tệp trên thiết bị").foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, alignment: .leading)
                VStack(spacing: 4) {
                    Slider(value: Binding(get: {
                        min(isScrubbing ? scrubPosition : library.position, max(library.duration, 0.001))
                    }, set: { value in
                        scrubPosition = value
                        // Các thay đổi accessibility không nhất thiết tạo chuỗi chạm kéo.
                        if !isScrubbing { library.seek(to: value) }
                    }), in: 0...max(library.duration, 0.001), onEditingChanged: { editing in
                        if editing {
                            scrubPosition = library.position
                            isScrubbing = true
                        } else if isScrubbing {
                            isScrubbing = false
                            library.seek(to: scrubPosition)
                        }
                    })
                        .disabled(library.duration <= 0)
                        .accessibilityLabel("Vị trí phát")
                    HStack {
                        Text(timeText(isScrubbing ? scrubPosition : library.position))
                        Spacer()
                        Text(timeText(library.duration))
                    }.font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
                if library.isBuffering {
                    HStack { ProgressView(); Text("Đang tải âm thanh…").font(.caption).foregroundStyle(.secondary) }
                } else if library.canRetryPlayback {
                    Button("Thử phát lại") { library.retryCurrentPlayback() }.font(.caption)
                }
                if library.current?.stableID?.hasPrefix("subsonic:") == true,
                   library.network.connection == .offline || library.network.connection == .cellular || library.network.isExpensive {
                    Text(library.network.label).font(.caption).foregroundStyle(.secondary)
                }
                HStack(spacing: 32) {
                    Button { library.toggleShuffle() } label: { Image(systemName: "shuffle") }
                        .foregroundStyle(library.shuffle ? look.accent : Color.secondary)
                        .accessibilityLabel("Phát ngẫu nhiên")
                    Button { library.previous() } label: { Image(systemName: "backward.fill") }
                    Button { library.toggle() } label: { Image(systemName: library.isPlaying ? "pause.fill" : "play.fill").font(.system(size: 38)) }
                    Button { library.next() } label: { Image(systemName: "forward.fill") }
                    Button { library.cycleRepeat() } label: { Image(systemName: library.repeatMode == 2 ? "repeat.1" : "repeat") }
                        .foregroundStyle(library.repeatMode == 0 ? Color.secondary : look.accent)
                        .accessibilityLabel(library.repeatMode == 0 ? "Lặp: tắt" : library.repeatMode == 1 ? "Lặp danh sách" : "Lặp một bài")
                }.font(.title2).foregroundStyle(.primary)
                HStack(spacing: 40) {
                    Button {
                        if let track = library.current { library.toggleFavorite(track) }
                    } label: {
                        Image(systemName: library.current.map { library.isFavorite($0) } == true ? "heart.fill" : "heart")
                    }.accessibilityLabel("Yêu thích")
                        .disabled(library.current?.serverFavoriteKey.map { library.updatingServerFavorites.contains($0) } ?? false)
                    Button { showQueue = true } label: { Image(systemName: "list.bullet") }
                        .accessibilityLabel("Danh sách nhạc")
                    Button { showLyrics = true } label: { Image(systemName: "quote.bubble") }
                        .accessibilityLabel("Lời bài hát")
                    Button { showAddToPlaylist = true } label: { Image(systemName: "text.badge.plus") }
                        .accessibilityLabel("Thêm vào playlist")
                    AirPlayPicker().frame(width: 30, height: 30)
                }.font(.title3)
                Spacer()
            }.padding(28)
            .sheet(item: $audioShare) { draft in AudioShareSheet(url: draft.url) }
            .sheet(isPresented: $showSleepTimer) { SleepTimerView().environmentObject(library) }
            .sheet(isPresented: $showPlayerVolume) { PlayerVolumeView().environmentObject(library) }
            .sheet(isPresented: $showABRepeat) { ABRepeatView().environmentObject(library) }
            .sheet(isPresented: $showLyrics) { LocalLyricsView().environmentObject(library) }
            .sheet(isPresented: $showTrackInfo) { TrackInfoView().environmentObject(library) }
            .sheet(isPresented: $showAddToPlaylist) {
                AddToPlaylistView(track: library.current).environmentObject(library)
            }
            .sheet(isPresented: $showQueue) {
                NavigationStack {
                    let needle = LibrarySearch.normalized(queueQuery)
                    let displayed = library.queue.filter {
                        LibrarySearch.matchesTrack(needle: needle, title: library.displayTitle($0), artist: library.displayArtist($0),
                                                   album: library.displayAlbum($0), genre: library.effectiveGenre($0), filename: $0.stableID == nil ? $0.id : nil)
                    }
                    List {
                        if !needle.isEmpty {
                            Text("Đang lọc \(displayed.count)/\(library.queue.count) mục. Phát một bài giữ hàng đợi gốc; xóa tìm kiếm để đổi thứ tự. Lưu hoặc xóa hàng đợi áp dụng cho toàn bộ danh sách.")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                        if displayed.isEmpty { Text("Không có bài phù hợp.").foregroundStyle(.secondary) }
                        ForEach(displayed) { track in
                            Button { library.playQueued(track); showQueue = false } label: {
                                HStack {
                                    Text(library.displayTitle(track)).foregroundStyle(.primary)
                                    Spacer()
                                    if library.current?.id == track.id { Image(systemName: "waveform").foregroundStyle(.purple) }
                                }
                            }
                            .moveDisabled(!needle.isEmpty)
                            .deleteDisabled(library.current?.id == track.id)
                        }
                        .onMove { offsets, destination in
                            guard needle.isEmpty else { return }
                            library.moveQueue(from: offsets, to: destination)
                        }
                        .onDelete { offsets in
                            let ids = Set(offsets.filter { displayed.indices.contains($0) }.map { displayed[$0].id })
                            library.removeQueueItems(ids: ids)
                        }
                    }
                    .searchable(text: $queueQuery, prompt: "Tìm trong hàng đợi")
                    .onDisappear { queueQuery = "" }
                    .navigationTitle("Hàng đợi")
                    .toolbar {
                        ToolbarItem(placement: .navigationBarLeading) { Button("Đóng") { showQueue = false } }
                        ToolbarItemGroup(placement: .navigationBarTrailing) {
                            Button { confirmClearQueue = true } label: { Image(systemName: "trash") }
                                .accessibilityLabel("Xóa hàng đợi, giữ bài đang phát")
                                .disabled(library.current == nil || library.queue.count <= 1)
                            Button { showQueueBatchRemoval = true } label: { Image(systemName: "checklist") }
                                .accessibilityLabel("Chọn và quản lý nhiều bài trong hàng đợi")
                                .disabled(library.current == nil || library.queue.count < 2)
                            Button { showQueueSort = true } label: { Image(systemName: "arrow.up.arrow.down") }
                                .accessibilityLabel("Sắp xếp các bài sau bài hiện tại")
                                .disabled(library.current == nil || library.queue.count < 2)
                            Button { showQueueSave = true } label: { Image(systemName: "text.badge.plus") }
                                .accessibilityLabel("Lưu hàng đợi thành playlist trên máy")
                                .disabled(library.queue.isEmpty)
                            EditButton()
                        }
                    }
                    .sheet(isPresented: $showQueueSave) { QueueSavePlaylistView().environmentObject(library) }
                    .sheet(isPresented: $showQueueSort) { QueueSortView().environmentObject(library) }
                    .sheet(isPresented: $showQueueBatchRemoval) { QueueBatchRemovalView().environmentObject(library) }
                    .confirmationDialog("Xóa hàng đợi?", isPresented: $confirmClearQueue, titleVisibility: .visible) {
                        Button("Xóa các bài khác", role: .destructive) { library.clearQueueKeepingCurrent() }
                        Button("Hủy", role: .cancel) { }
                    } message: { Text("Giữ bài đang phát, xóa các mục khác khỏi hàng đợi. Tệp nhạc và playlist không bị xóa.") }
                }
            }
            .alert("Player", isPresented: Binding(get: { library.errorMessage != nil || bookmarkStatus != nil }, set: { if !$0 { library.errorMessage = nil; bookmarkStatus = nil } })) {
                Button("Đóng", role: .cancel) { library.errorMessage = nil; bookmarkStatus = nil }
            } message: { Text(library.errorMessage ?? bookmarkStatus ?? "") }
            .confirmationDialog(library.useServerReplayGain ? "Tắt ReplayGain máy chủ?" : "Bật ReplayGain máy chủ?", isPresented: $confirmServerReplayGain, titleVisibility: .visible) {
                Button(library.useServerReplayGain ? "Tắt" : "Bật thử nghiệm") { library.setUseServerReplayGain(!library.useServerReplayGain) }
                Button("Hủy", role: .cancel) { }
            } message: {
                Text("Ứng dụng sẽ tạm dừng khi thay đổi; kiểm tra âm lượng trước khi phát lại. Chỉ giảm theo track/album gain và peak máy chủ báo, bỏ qua baseGain/fallbackGain. Máy chủ có thể đã chuẩn hóa hoặc chuyển mã, gây giảm âm hai lần. Tính năng thử nghiệm không bảo đảm chuẩn hóa hay chống clipping; mặc định tắt.")
            }
            .confirmationDialog("Thay dấu vị trí cũ?", isPresented: $confirmBookmarkOverwrite, titleVisibility: .visible) {
                Button("Lưu vị trí hiện tại") {
                    if let id = pendingBookmarkTrackID, library.current?.id == id { saveBookmark() }
                    else { library.errorMessage = "Bài đang phát đã thay đổi; chưa thay dấu vị trí." }
                    pendingBookmarkTrackID = nil
                }
                Button("Hủy", role: .cancel) { pendingBookmarkTrackID = nil }
            } message: { Text("Mỗi bài chỉ có một dấu; vị trí lúc xác nhận sẽ thay dấu cũ của bài này.") }
            .navigationTitle("Đang phát").navigationBarTitleDisplayMode(.inline)
            .tint(look.accent)
            .onAppear { coverRound = UserDefaults.standard.bool(forKey: coverPreferenceKey) }
            .onChange(of: library.current?.id) { _ in isScrubbing = false; scrubPosition = 0 }
            .onChange(of: lookName) { _ in coverRound = UserDefaults.standard.bool(forKey: coverPreferenceKey) }
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) { Button("Đóng") { dismiss() } }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Menu {
                        Button("Thông tin bài hát") { showTrackInfo = true }
                        if library.current?.stableID == nil && library.current != nil {
                            if let current = library.current, library.bookmarks[current.id] != nil {
                                Button("Tua tới dấu đã lưu") {
                                    if !library.seekToCurrentBookmark() { library.errorMessage = "Không thể tua tới dấu: chưa biết thời lượng hoặc vị trí đã lưu vượt quá thời lượng hiện tại." }
                                }
                            }
                            Button("Lưu dấu vị trí bài này") {
                                if let track = library.current, library.bookmarks[track.id] != nil {
                                    pendingBookmarkTrackID = track.id
                                    confirmBookmarkOverwrite = true
                                } else { saveBookmark() }
                            }
                        }
                        if let track = library.current, track.stableID == nil {
                            Button("Chia sẻ tệp nhạc") { audioShare = library.shareAudio(track) }
                        }
                        Button(library.abRange == nil ? "Lặp đoạn A–B" : "Lặp đoạn A–B · đang bật") { showABRepeat = true }
                        Menu("Tua nhanh · \(library.jumpSeconds) giây") {
                            Button("Lùi \(library.jumpSeconds) giây") { library.jump(forward: false) }
                            Button("Tiến \(library.jumpSeconds) giây") { library.jump(forward: true) }
                            Divider()
                            ForEach(PlaybackJumpPolicy.supportedIntervals, id: \.self) { interval in
                                Button {
                                    library.setJumpSeconds(interval)
                                } label: {
                                    if interval == library.jumpSeconds { Label("\(interval) giây", systemImage: "checkmark") }
                                    else { Text("\(interval) giây") }
                                }
                            }
                        }
                        Button("Âm lượng player · \(library.playerVolumePercent)%") { showPlayerVolume = true }
                        Menu("Tốc độ phát · \(String(format: "%g", library.playbackRate))×") {
                            ForEach(PlaybackSpeed.supported, id: \.self) { speed in
                                Button {
                                    library.setPlaybackRate(speed)
                                } label: {
                                    if speed == library.playbackRate { Label("\(String(format: "%g", speed))×", systemImage: "checkmark") }
                                    else { Text("\(String(format: "%g", speed))×") }
                                }
                            }
                        }
                        Menu("Cao độ khi đổi tốc độ · \(library.playbackPitchMode.label)") {
                            ForEach(PlaybackPitchMode.allCases) { mode in
                                Button { library.setPlaybackPitchMode(mode) } label: {
                                    if mode == library.playbackPitchMode { Label(mode.label, systemImage: "checkmark") }
                                    else { Text(mode.label) }
                                }
                            }
                        }
                        Menu("ReplayGain thử nghiệm · \(library.replayGainMode.label)") {
                            ForEach(ReplayGainMode.allCases) { mode in
                                Button { library.setReplayGainMode(mode) } label: {
                                    if mode == library.replayGainMode { Label(mode.label, systemImage: "checkmark") }
                                    else { Text(mode.label) }
                                }
                            }
                            Divider()
                            Button(library.useServerReplayGain ? "Tắt ReplayGain máy chủ…" : "Bật ReplayGain máy chủ…") { confirmServerReplayGain = true }
                        }
                        Menu(library.sleepEnd != nil || library.sleepTracksRemaining != nil ? "Hẹn giờ tắt · đang bật" : "Hẹn giờ tắt") {
                            Toggle("Giảm âm lượng 10 giây cuối", isOn: $library.sleepFadeEnabled)
                            ForEach([5, 15, 30, 45, 60], id: \.self) { minutes in
                                Button("Sau \(minutes) phút") { library.sleepAfter(minutes: minutes) }
                            }
                            Button("Tùy chỉnh và xem thời gian còn lại") { showSleepTimer = true }
                            Button("Sau bài hiện tại") { library.sleepAtEndOfTrack() }
                            if library.sleepEnd != nil || library.sleepTracksRemaining != nil {
                                Button("Tắt hẹn giờ", role: .destructive) { library.cancelSleepTimer() }
                            }
                        }
                        Picker("Phong cách", selection: $lookName) {
                            ForEach(PlayerLook.allCases) { item in Text(item.rawValue).tag(item.rawValue) }
                        }
                        Toggle("Ảnh bìa hình tròn", isOn: Binding(get: { coverRound }, set: { value in
                            coverRound = value
                            UserDefaults.standard.set(value, forKey: coverPreferenceKey)
                        }))
                    } label: { Image(systemName: "paintpalette") }
                    .accessibilityLabel("Tùy chỉnh player")
                }
            }
        }
    }
    private func saveBookmark() {
        if library.saveCurrentBookmark() { bookmarkStatus = "Đã lưu dấu vị trí hiện tại." }
        else { library.errorMessage = "Không thể lưu dấu: cần đợi tua xong và có bài cục bộ với thời lượng, vị trí hợp lệ." }
    }
}


struct PlaylistListView: View {
    @EnvironmentObject var library: LocalLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var creating = false
    @State private var importingM3U = false
    @State private var importingCSVPlaylist = false
    @State private var readingM3U = false
    @State private var pendingM3U: M3UCodec.ImportVariants?
    @State private var m3uMatchMode = M3UImportMode.filename
    @State private var pendingM3UName = ""
    @State private var keepMissingM3U = false
    @State private var deletionReview: PlaylistDeletionReview?
    @State private var playlistQuery = ""
    @State private var importMessage: String?
    @State private var name = ""
    var body: some View {
        let needle = LibrarySearch.normalized(playlistQuery)
        let displayed = library.playlists.filter { LibrarySearch.matches(needle: needle, fields: [$0.name]) }
        let available = Set(library.tracks.filter { $0.stableID == nil }.map(\.id))
        NavigationStack {
            List {
                NavigationLink {
                    PlaylistMissingAuditView().environmentObject(library)
                } label: {
                    Label("Rà soát playlist thiếu tệp", systemImage: "exclamationmark.triangle")
                }
                NavigationLink {
                    PlaylistCompareView().environmentObject(library)
                } label: {
                    Label("So sánh và kết hợp playlist", systemImage: "square.stack.3d.up")
                }
                NavigationLink {
                    OrphanPlaylistCoversView().environmentObject(library)
                } label: {
                    Label("Quản lý ảnh bìa playlist cũ", systemImage: "photo.on.rectangle.angled")
                }
                if displayed.isEmpty {
                    Text(library.playlists.isEmpty ? "Chưa có playlist. Nhấn + để tạo." : "Không tìm thấy playlist.").foregroundStyle(.secondary)
                }
                ForEach(displayed) { playlist in
                    NavigationLink {
                        PlaylistDetailView(playlistID: playlist.id)
                            .onAppear { library.rememberSearchGroup(.playlist(playlist.id), query: playlistQuery) }
                    } label: {
                        HStack {
                            PlaylistCoverThumbnail(playlist: playlist, size: 48).environmentObject(library)
                            VStack(alignment: .leading) {
                                Text(playlist.name)
                                Text("\(playlist.trackIDs.filter { available.contains($0) }.count) bài").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .onDelete { offsets in
                    let selected = offsets.map { displayed[$0] }
                    if let review = PlaylistDeletionReview.make(selected: selected, current: library.playlists) {
                        deletionReview = review
                    } else { importMessage = "Không thể xem trước: danh sách playlist đã đổi hoặc không hợp lệ." }
                }
            }
            .searchable(text: $playlistQuery, prompt: "Tìm playlist")
            .navigationTitle("Playlist")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) { Button("Đóng") { dismiss() } }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Menu {
                        Button("Tạo playlist") { creating = true }
                        Button(readingM3U ? "Đang đọc M3U…" : "Nhập playlist M3U") { importingM3U = true }.disabled(readingM3U)
                        Button("Nhập playlist CSV") { importingCSVPlaylist = true }
                    } label: { Image(systemName: "plus") }
                }
            }
            .sheet(isPresented: $importingCSVPlaylist) { PlaylistCSVImportView().environmentObject(library) }
            .fileImporter(isPresented: $importingM3U, allowedContentTypes: [.data], allowsMultipleSelection: false) { result in
                do {
                    guard let url = try result.get().first else { return }
                    readingM3U = true
                    Task {
                        defer { readingM3U = false }
                        do {
                            let parsed = try await Task.detached(priority: .userInitiated) { try M3UCodec.readVariants(url) }.value
                            guard !parsed.strict.names.isEmpty || !parsed.basename.names.isEmpty || !parsed.extended.entries.isEmpty else { importMessage = "Không tìm thấy tên tệp hợp lệ, hoặc tên gốc bị mơ hồ trong playlist."; return }
                            pendingM3UName = url.deletingPathExtension().lastPathComponent
                            keepMissingM3U = false
                            m3uMatchMode = .filename
                            pendingM3U = parsed
                        } catch M3UCodec.ImportFailure.unsupported { importMessage = "Chọn tệp M3U, M3U8 hoặc TXT." }
                        catch M3UCodec.ImportFailure.empty { importMessage = "Tệp trống." }
                        catch BoundedFileReader.Failure.tooLarge { importMessage = "Tệp lớn hơn 2 MB." }
                        catch { importMessage = "Không thể đọc M3U UTF-8 hoặc danh sách quá lớn." }
                    }
                } catch { importMessage = "Không thể chọn tệp playlist." }
            }
            .sheet(isPresented: Binding(get: { pendingM3U != nil }, set: { if !$0 { pendingM3U = nil } })) {
                if let variants = pendingM3U {
                    let metadataPlan = m3uMatchMode == .metadata ? library.m3uMetadataPlan(variants.extended) : nil
                    let parsed: M3UCodec.ParseResult = {
                        switch m3uMatchMode {
                        case .filename: return variants.strict
                        case .path: return variants.basename
                        case .metadata:
                            return M3UCodec.ParseResult(names: metadataPlan?.ids ?? [], invalidCount: metadataPlan?.invalid ?? 0,
                                                        duplicateCount: metadataPlan?.duplicates ?? 0, mappedPathCount: 0, ambiguousCount: metadataPlan?.ambiguous ?? 0)
                        }
                    }()
                    let keepMissing = m3uMatchMode != .metadata && keepMissingM3U
                    let index = library.localIndex
                    let importPlan = M3UCodec.plan(parsed, available: index.available, keepMissing: keepMissing, ambiguous: index.ambiguous)
                    NavigationStack {
                        Form {
                            Section("Cách đối chiếu") {
                                Picker("Phương pháp", selection: $m3uMatchMode) {
                                    ForEach(M3UImportMode.allCases) { mode in Text(mode.rawValue).tag(mode) }
                                }
                                Text("Đường dẫn chỉ dùng để lấy tên cuối, không mở hoặc tải URL. EXTINF khớp đúng tên bài và nghệ sĩ (không phân biệt chữ hoa), chỉ chọn khi có đúng một bài. Trùng tên không chứng minh cùng bản thu; hãy kiểm tra trước khi nhập.")
                                    .font(.footnote).foregroundStyle(.secondary)
                            }
                            Section("Xem trước") {
                                Text("Có trên máy: \(importPlan.availableCount) · Chưa có: \(importPlan.missingCount) · ID mơ hồ bị bỏ: \(importPlan.ambiguousCount)")
                                if m3uMatchMode != .metadata {
                                    Text("Bỏ qua: \(parsed.invalidCount) đường dẫn/tên không hỗ trợ, \(parsed.duplicateCount) mục trùng.")
                                }
                                if m3uMatchMode == .path {
                                    Text("Đã lấy tên từ \(parsed.mappedPathCount) đường dẫn; bỏ \(parsed.ambiguousCount) mục có tên gốc mơ hồ.")
                                }
                                if m3uMatchMode == .metadata {
                                    if let plan = metadataPlan {
                                        Text("EXTINF: \(plan.ids.count) bài khớp duy nhất · \(plan.missing) không khớp · \(plan.ambiguous) mơ hồ · \(plan.duplicates) lặp · \(plan.invalid) dòng không hợp lệ.")
                                        Text("Thông tin dựa trên metadata và tên tùy chỉnh đã tải; không tìm trên mạng, không tạo tham chiếu cho bài thiếu.").font(.caption).foregroundStyle(.secondary)
                                    } else { Text("Thư viện quá 50.000 bài; không thể đối chiếu metadata.").foregroundStyle(.secondary) }
                                }
                                ForEach(Array(parsed.names.prefix(20)), id: \.self) { name in
                                    HStack { Text(name); Spacer(); Text(index.ambiguous.contains(name) ? "ID mơ hồ" : (index.available.contains(name) ? "Có" : "Thiếu")).foregroundStyle(.secondary) }
                                        .font(.caption)
                                }
                                if parsed.names.count > 20 { Text("Chỉ hiển thị 20 tên đầu; nhập sẽ xử lý tất cả mục hợp lệ.").font(.caption).foregroundStyle(.secondary) }
                                if m3uMatchMode != .metadata {
                                    Toggle("Giữ tham chiếu bài chưa có", isOn: $keepMissingM3U)
                                    Text("Nhập lại tệp với đúng tên để liên kết. Bài chưa có không thể phát.")
                                        .font(.footnote).foregroundStyle(.secondary)
                                }
                            }
                        }
                        .navigationTitle("Nhập playlist")
                        .toolbar {
                            ToolbarItem(placement: .navigationBarLeading) { Button("Hủy") { pendingM3U = nil } }
                            ToolbarItem(placement: .navigationBarTrailing) {
                                Button("Nhập") {
                                    if m3uMatchMode == .metadata && (metadataPlan == nil || library.m3uMetadataPlan(variants.extended) != metadataPlan) {
                                        importMessage = "Metadata hoặc thư viện đã thay đổi; hãy xem trước lại."
                                        pendingM3U = nil
                                        return
                                    }
                                    if let report = library.importM3U(name: pendingM3UName, parsed: parsed, keepMissing: keepMissing, expected: importPlan) {
                                        importMessage = "Đã thêm playlist: \(report.imported) bài có trên máy; \(report.missing) bài chưa có" + (keepMissing ? " được giữ tham chiếu" : " bị bỏ qua") + "; \(report.ambiguous) ID mơ hồ bị bỏ."
                                    } else { importMessage = "Thư viện đã thay đổi, không có bài phù hợp hoặc đã đạt giới hạn playlist. Hãy xem trước lại." }
                                    pendingM3U = nil
                                }
                            }
                        }
                    }
                }
            }
            .alert("Nhập M3U", isPresented: Binding(get: { importMessage != nil }, set: { if !$0 { importMessage = nil } })) {
                Button("Đóng", role: .cancel) { importMessage = nil }
            } message: { Text(importMessage ?? "") }
            .confirmationDialog("Xóa playlist?", isPresented: Binding(get: { deletionReview != nil }, set: { if !$0 { deletionReview = nil } }), titleVisibility: .visible) {
                if let review = deletionReview {
                    Button("Xóa \(review.targets.count) playlist", role: .destructive) {
                        if library.deleteReviewedPlaylists(review) { importMessage = "Đã xóa \(review.targets.count) playlist; tệp nhạc và ảnh bìa không bị xóa." }
                        else { importMessage = "Playlist đã đổi, không còn tồn tại hoặc không lưu được; chưa xóa. Hãy chọn lại." }
                        deletionReview = nil
                    }
                }
                Button("Hủy", role: .cancel) { deletionReview = nil }
            } message: {
                if let review = deletionReview {
                    let names = review.targets.prefix(5).map(\.name).joined(separator: ", ")
                    Text("Xóa: \(names)\(review.targets.count > 5 ? " và các playlist khác" : ""). Thao tác này không thể hoàn tác trong ứng dụng; tệp nhạc không bị xóa. Ảnh bìa tùy chọn được giữ lại để bạn tự rà soát.")
                }
            }
            .alert("Playlist mới", isPresented: $creating) {
                TextField("Tên playlist", text: $name)
                Button("Tạo") { library.createPlaylist(name); name = "" }
                Button("Hủy", role: .cancel) { name = "" }
            }
        }
    }
}

struct PlaylistDetailView: View {
    @EnvironmentObject var library: LocalLibrary
    let playlistID: UUID
    @AppStorage("onye.playlist.orderLocked") private var orderLocked = true
    @State private var showBatchRemove = false
    @State private var showPossibleDuplicates = false
    @State private var showTransfer = false
    @State private var relinkMissing: PlaylistMissingSelection?
    @State private var showMissingRemoval = false
    @State private var showPlaylistCover = false
    @State private var showAddTracks = false
    @State private var showRename = false
    @State private var newName = ""
    @State private var showExport = false
    @State private var showExportOptions = false
    @State private var exportScope = M3UExportScope.all
    @State private var exportPending = false
    @State private var exportExtended = false
    @State private var exportDocument = M3UDocument(data: Data())
    @State private var exportError = false
    @State private var showCSV = false
    @State private var csvDocument = ListeningReportDocument(data: Data())
    @State private var copyMessage: String?
    @State private var sortMessage: String?
    @State private var pendingSort: LibrarySort?
    @AppStorage(PlaylistViewSort.preferenceKey) private var viewSortName = PlaylistViewSort.custom.rawValue
    @AppStorage(PlaylistViewSort.reversePreferenceKey) private var viewReversed = false
    @State private var query = ""
    var body: some View {
        let viewSort = PlaylistViewSort.selection(viewSortName)
        let allTracks = library.playlistTracks(playlistID)
        let allMissing = library.missingPlaylistIDs(playlistID)
        let conflicts = (library.playlists.first { $0.id == playlistID }?.trackIDs ?? []).filter {
            library.localIndex.ambiguous.contains($0)
        }
        let needle = LibrarySearch.normalized(query)
        let filtered = allTracks.filter {
            PlaylistPolicy.matchesSearch(needle: needle, title: library.displayTitle($0), artist: library.displayArtist($0),
                                         album: library.displayAlbum($0), filename: $0.id)
        }
        let tracks = library.sortedPlaylistView(filtered, order: viewSort, reversed: viewReversed)
        let missing = allMissing.filter { LibrarySearch.matches(needle: needle, fields: [$0]) }
        List {
            PlaylistDurationSummaryView(tracks: allTracks, missingCount: allMissing.count, conflictCount: conflicts.count)
            Section("Thứ tự hiển thị") {
                Picker("Sắp xếp tạm", selection: $viewSortName) {
                    ForEach(PlaylistViewSort.allCases) { option in Text(option.label).tag(option.rawValue) }
                }
                if viewSort == .listeningTime {
                    Text("Thời gian ước tính chỉ tính các lượt cục bộ mới có thời lượng trong tối đa 1.000 sự kiện đang lưu. Lịch sử tắt, lượt cũ hoặc dữ liệu thiếu không được xem là 0. Khác tổng thời gian của Android; xóa lịch sử sẽ thay đổi thứ tự.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if viewSort != .custom {
                    Toggle("Đảo thứ tự", isOn: $viewReversed)
                    Text("Áp dụng cho các playlist trên thiết bị; chỉ thay đổi hiển thị và thứ tự phát, không sửa playlist đã lưu. Kéo bị tắt; mục thiếu không được sắp cùng bài có trên máy. Đảo thứ tự cũng đảo vị trí bài thiếu metadata.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            if !tracks.isEmpty { CollectionPlaybackControls(tracks: tracks) }
            if !needle.isEmpty {
                Text("Đang lọc: \(tracks.count) bài có trên máy, \(missing.count) mục thiếu. Phát và thêm hàng đợi áp dụng cho kết quả đang hiện; xóa tìm kiếm để đổi thứ tự playlist.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Text(viewSort != .custom ? "Muốn kéo bài, chọn Thứ tự đã lưu và xóa tìm kiếm." : (orderLocked ? "Kéo đổi thứ tự đang khóa. Mở khóa trong menu sắp xếp rồi nhấn Sửa để kéo." : "Đã mở khóa kéo đổi thứ tự. Nhấn Sửa để kéo; có thể khóa lại trong menu sắp xếp."))
                .font(.footnote).foregroundStyle(.secondary)
            if !conflicts.isEmpty {
                Text("Có \(conflicts.count) mục trùng định danh trong thư viện. Onye giữ liên kết nhưng không phát các mục này. Hãy kiểm tra tên tệp và làm mới thư viện.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if allTracks.isEmpty && allMissing.isEmpty && conflicts.isEmpty { Text("Chưa có bài hát. Thêm bài vào playlist.").foregroundStyle(.secondary) }
            else if !needle.isEmpty && tracks.isEmpty && missing.isEmpty { Text("Không tìm thấy bài hoặc mục thiếu.").foregroundStyle(.secondary) }
            ForEach(tracks) { track in
                Button { library.play(track, in: tracks) } label: {
                    HStack {
                        Text(library.displayTitle(track)).foregroundStyle(.primary)
                        Spacer()
                        if library.current?.id == track.id { Image(systemName: "waveform").foregroundStyle(.purple) }
                    }
                }
                .moveDisabled(!PlaylistViewSortRules.canDrag(locked: orderLocked, searching: !needle.isEmpty, order: viewSort))
            }
            .onDelete { offsets in offsets.map { tracks[$0] }.forEach { library.remove($0, from: playlistID) } }
            .onMove { offsets, destination in
                guard PlaylistViewSortRules.canDrag(locked: orderLocked, searching: !needle.isEmpty, order: viewSort) else { return }
                _ = library.movePlaylistTracks(playlistID, from: offsets, to: destination)
            }
            if !missing.isEmpty {
                Section("Chưa có trên máy (\(missing.count))") {
                    Text("Nhập lại tệp cùng tên, chạm để chọn bài khác thay thế, hoặc vuốt để gỡ tham chiếu.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Button("Chọn nhiều mục thiếu để gỡ") { showMissingRemoval = true }
                    ForEach(missing, id: \.self) { name in
                        Button { relinkMissing = PlaylistMissingSelection(id: name) } label: {
                            HStack { Text(name); Spacer(); Image(systemName: "link") }.foregroundStyle(.secondary)
                        }
                    }
                        .onDelete { offsets in
                            if let result = library.removeMissingFromPlaylist(playlistID, ids: Set(offsets.map { missing[$0] })) {
                                sortMessage = "Đã gỡ \(result.removed) mục thiếu; bỏ qua \(result.skipped). Có thể hoàn tác trong màn gỡ nhiều bài nếu playlist chưa đổi."
                            } else { sortMessage = "Không thể gỡ: playlist không còn hoặc dữ liệu không hợp lệ." }
                        }
                }
            }
        }
        .searchable(text: $query, prompt: "Tìm trong playlist")
        .navigationTitle(library.playlists.first(where: { $0.id == playlistID })?.name ?? "Playlist")
        .toolbar {
            ToolbarItemGroup(placement: .navigationBarTrailing) {
                Button { newName = library.playlists.first(where: { $0.id == playlistID })?.name ?? ""; showRename = true } label: { Image(systemName: "pencil") }
                    .accessibilityLabel("Đổi tên playlist")
                Button { showAddTracks = true } label: { Image(systemName: "plus") }
                    .accessibilityLabel("Thêm bài vào playlist")
                Button { showBatchRemove = true } label: { Image(systemName: "checklist") }
                    .accessibilityLabel("Gỡ nhiều bài khỏi playlist")
                Menu {
                    Button("Ảnh bìa playlist") { showPlaylistCover = true }
                    Button("Kiểm tra bài có thể trùng") { showPossibleDuplicates = true }
                    Button("Thêm bài sang playlist khác") { showTransfer = true }
                    Divider()
                    if library.playlistRelinkUndo?.playlistID == playlistID {
                        Button("Hoàn tác lần thay mục thiếu") {
                            switch library.undoPlaylistRelink(playlistID) {
                            case .restored: sortMessage = "Đã khôi phục tham chiếu trước khi thay."
                            case .conflict: sortMessage = "Playlist đã thay đổi; không hoàn tác để tránh ghi đè."
                            case .unavailable: sortMessage = "Không còn thao tác có thể hoàn tác."
                            case .encodingFailed: sortMessage = "Không thể lưu playlist; chưa thay đổi dữ liệu."
                            }
                        }
                        Divider()
                    }
                    if library.playlistAddUndo?.playlistID == playlistID {
                        Button("Hoàn tác lần thêm nhiều bài gần nhất") {
                            switch library.undoPlaylistAdd(playlistID) {
                            case .restored: sortMessage = "Đã hoàn tác lần thêm nhiều bài."
                            case .conflict: sortMessage = "Playlist đã thay đổi sau lần thêm; không hoàn tác để tránh ghi đè."
                            case .unavailable: sortMessage = "Không còn thao tác có thể hoàn tác."
                            case .encodingFailed: sortMessage = "Không thể mã hóa playlist; chưa thay đổi dữ liệu."
                            }
                        }
                        Divider()
                    }
                    Button(orderLocked ? "Mở khóa kéo đổi thứ tự" : "Khóa kéo đổi thứ tự") { orderLocked.toggle() }
                    Divider()
                    ForEach(LibrarySort.allCases) { order in
                        Button(order.label) { pendingSort = order }
                    }
                    if library.playlistSortUndo?.playlistID == playlistID {
                        Divider()
                        Button("Hoàn tác đổi thứ tự gần nhất") {
                            switch library.undoPlaylistSort(playlistID) {
                            case .restored: sortMessage = "Đã khôi phục thứ tự trước thao tác sắp xếp hoặc kéo gần nhất."
                            case .conflict: sortMessage = "Playlist đã thay đổi sau lần đổi thứ tự; không hoàn tác để tránh ghi đè."
                            case .unavailable: sortMessage = "Không còn thao tác có thể hoàn tác."
                            case .encodingFailed: sortMessage = "Không thể lưu playlist; chưa thay đổi dữ liệu."
                            }
                        }
                    }
                } label: { Image(systemName: "arrow.up.arrow.down") }
                    .accessibilityLabel("Sắp xếp hoặc hoàn tác thêm bài")
                Button {
                    copyMessage = library.duplicatePlaylist(playlistID) ? "Đã tạo bản sao playlist." : "Không thể sao chép: playlist không còn hoặc đã đạt giới hạn."
                } label: { Image(systemName: "doc.on.doc") }
                    .accessibilityLabel("Sao chép playlist")
                Menu {
                    Button("Xuất playlist M3U") { exportScope = .all; exportExtended = false; showExportOptions = true }
                    Button("Xuất danh sách CSV") {
                        if let data = library.exportPlaylistReport(playlistID) {
                            csvDocument = ListeningReportDocument(data: data)
                            showCSV = true
                        } else { sortMessage = "Không thể tạo CSV: playlist không còn, nội dung không hợp lệ hoặc vượt 10 MB." }
                    }
                } label: { Image(systemName: "square.and.arrow.up") }
                    .accessibilityLabel("Xuất playlist")
                EditButton()
            }
        }
        .sheet(isPresented: $showPlaylistCover) { PlaylistCoverEditorView(playlistID: playlistID).environmentObject(library) }
        .sheet(isPresented: $showMissingRemoval) { PlaylistMissingRemovalView(playlistID: playlistID).environmentObject(library) }
        .sheet(item: $relinkMissing) { item in
            PlaylistRelinkView(playlistID: playlistID, missingID: item.id).environmentObject(library)
        }
        .sheet(isPresented: $showAddTracks) { PlaylistAddTracksView(playlistID: playlistID).environmentObject(library) }
        .sheet(isPresented: $showBatchRemove) { PlaylistBatchRemoveView(playlistID: playlistID).environmentObject(library) }
        .sheet(isPresented: $showPossibleDuplicates) { PlaylistPossibleDuplicatesView(playlistID: playlistID).environmentObject(library) }
        .sheet(isPresented: $showTransfer) { PlaylistTransferView(sourceID: playlistID).environmentObject(library) }
        .sheet(isPresented: $showExportOptions, onDismiss: {
            if let plan = library.exportM3UPlan(playlistID, scope: exportScope, extended: exportExtended), exportPending {
                exportPending = false
                exportDocument = M3UDocument(data: plan.data)
                showExport = true
            } else if exportPending { exportPending = false; exportError = true }
        }) {
            NavigationStack {
                Form {
                    Section("Phạm vi xuất") {
                        Picker("Mục trong M3U", selection: $exportScope) {
                            ForEach(M3UExportScope.allCases) { scope in Text(scope.rawValue).tag(scope) }
                        }
                        Text("Playlist có \(allTracks.count) bài trên máy và \(library.missingPlaylistIDs(playlistID).count) mục thiếu. M3U chứa tên tệp và có thể kèm metadata, không chứa âm thanh; các mục thiếu chỉ phát được sau khi tệp có mặt.")
                            .font(.footnote).foregroundStyle(.secondary)
                        if exportScope == .available {
                            Text("Các mục thiếu sẽ bị bỏ khỏi tệp xuất; playlist gốc không thay đổi.").font(.footnote).foregroundStyle(.secondary)
                        }
                        Toggle("Thêm tên bài và nghệ sĩ EXTINF", isOn: $exportExtended)
                        if exportExtended {
                            if let plan = library.exportM3UPlan(playlistID, scope: exportScope, extended: true) {
                                Text("Có EXTINF: \(plan.extendedEntries) · Không đủ metadata hoặc không hợp lệ: \(plan.withoutExtendedMetadata). Mọi mục được chọn vẫn có dòng tên tệp.")
                                    .font(.footnote).foregroundStyle(.secondary)
                            } else {
                                Text("Không thể tạo M3U trong giới hạn 10.000 mục / 2 MB.").font(.footnote).foregroundStyle(.secondary)
                            }
                            Text("EXTINF chứa tên bài và nghệ sĩ, có thể tiết lộ thư viện. Ứng dụng chỉ đọc EXTINF có thể bỏ các mục không có metadata.").font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
                .navigationTitle("Xuất playlist M3U")
                .toolbar {
                    ToolbarItem(placement: .navigationBarLeading) { Button("Hủy") { showExportOptions = false } }
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button("Tiếp tục") { exportPending = true; showExportOptions = false }
                    }
                }
            }
        }
        .fileExporter(isPresented: $showExport, document: exportDocument, contentType: .plainText, defaultFilename: "onye-playlist.m3u") { result in
            if case .failure = result { exportError = true }
        }
        .fileExporter(isPresented: $showCSV, document: csvDocument, contentType: .commaSeparatedText, defaultFilename: "onye-playlist.csv") { result in
            if case .failure = result { sortMessage = "Không thể xuất CSV." }
        }
        .confirmationDialog("Sắp xếp playlist?", isPresented: Binding(get: { pendingSort != nil }, set: { if !$0 { pendingSort = nil } }), titleVisibility: .visible) {
            if let order = pendingSort {
                Button("Sắp xếp theo \(order.label.lowercased())") {
                    if let changed = library.sortPlaylist(playlistID, order: order) {
                        sortMessage = changed ? "Đã sắp xếp. Có thể hoàn tác trong phiên nếu playlist chưa thay đổi." : "Playlist đã theo thứ tự này."
                    } else { sortMessage = "Không thể sắp xếp: playlist không còn hoặc dữ liệu không hợp lệ." }
                    pendingSort = nil
                }
            }
            Button("Hủy", role: .cancel) { pendingSort = nil }
        } message: { Text("Sắp xếp toàn bộ bài có trên máy, kể cả bài bị ẩn bởi tìm kiếm; mục thiếu giữ vị trí. Khóa kéo không ngăn sắp xếp có xác nhận. Không thay đổi tệp hoặc hàng đợi hiện tại.") }
        .alert("Sắp xếp playlist", isPresented: Binding(get: { sortMessage != nil }, set: { if !$0 { sortMessage = nil } })) {
            Button("Đóng", role: .cancel) { sortMessage = nil }
        } message: { Text(sortMessage ?? "") }
        .alert("Sao chép playlist", isPresented: Binding(get: { copyMessage != nil }, set: { if !$0 { copyMessage = nil } })) {
            Button("Đóng", role: .cancel) { copyMessage = nil }
        } message: { Text(copyMessage ?? "") }
        .alert("Không thể xuất playlist", isPresented: $exportError) {
            Button("Đóng", role: .cancel) { }
        } message: {
            Text("Playlist không còn tồn tại, tên tệp không hỗ trợ, phạm vi xuất hơn 10.000 mục hoặc tệp xuất vượt quá 2 MB.")
        }
        .alert("Đổi tên playlist", isPresented: $showRename) {
            TextField("Tên playlist", text: $newName)
            Button("Lưu") { library.renamePlaylist(playlistID, to: newName) }
            Button("Hủy", role: .cancel) { }
        }
    }
}

struct PlaylistAddTracksView: View {
    @EnvironmentObject private var library: LocalLibrary
    @Environment(\.dismiss) private var dismiss
    let playlistID: UUID
    @State private var query = ""
    @State private var selecting = false
    @State private var selected: Set<String> = []
    @State private var message: String?
    @State private var review: PlaylistReviewedAdd?
    @State private var confirm = false
    var body: some View {
        let needle = LibrarySearch.normalized(query)
        let tracks = library.tracks.filter { library.localIndex.matches($0) }.filter {
            PlaylistPolicy.matchesSearch(needle: needle, title: library.displayTitle($0), artist: library.displayArtist($0), album: library.displayAlbum($0), filename: $0.id)
        }
        let existing = Set(library.playlists.first(where: { $0.id == playlistID })?.trackIDs ?? [])
        NavigationStack {
            List {
                if !selecting {
                    Text("Bài đã có không thể gỡ tại màn thêm. Để gỡ, quay lại playlist hoặc dùng Gỡ nhiều bài.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                if selecting {
                    Section {
                        Text("Chọn tối đa 1.000 bài rồi xem trước. Bài đã có không được chọn lại; thứ tự thêm theo thư viện.")
                            .font(.footnote).foregroundStyle(.secondary)
                        Button("Chọn tất cả kết quả đang hiện") {
                            var updated = selected
                            for track in tracks where !existing.contains(track.id) && updated.count < PlaylistPolicy.maximumAddBatch { updated.insert(track.id) }
                            selected = updated
                            if tracks.contains(where: { !existing.contains($0.id) && !updated.contains($0.id) }) {
                                message = "Chỉ chọn tối đa 1.000 bài mỗi lần; một số bài chưa được chọn."
                            }
                        }
                        Button("Bỏ chọn tất cả") { selected.removeAll() }.disabled(selected.isEmpty)
                    }
                }
                if let review = review {
                    Section("Xem trước") {
                        Text("Sẽ thêm \(review.appended.count) bài; bỏ qua \(review.duplicates) bài đã có và \(review.overLimit) bài vượt giới hạn.")
                        Text("Lựa chọn bị ẩn do tìm kiếm vẫn được xét. Thứ tự thêm theo thư viện tại lúc xem trước.")
                            .font(.footnote).foregroundStyle(.secondary)
                        DisclosureGroup("Tên tệp sẽ thêm") {
                            ForEach(review.appended, id: \.self) { id in Text(id).font(.caption).textSelection(.enabled) }
                        }
                        Button("Xác nhận thêm") { confirm = true }.disabled(review.appended.isEmpty)
                    }
                }
                ForEach(tracks) { track in
                    let added = existing.contains(track.id)
                    Button {
                        if selecting {
                            if selected.contains(track.id) { selected.remove(track.id) }
                            else if selected.count < PlaylistPolicy.maximumAddBatch { selected.insert(track.id) }
                            else { message = "Chỉ chọn tối đa 1.000 bài mỗi lần." }
                        } else if !added { library.add(track, to: playlistID) }
                    } label: {
                        HStack {
                            CoverThumbnail(image: library.artwork(for: track.id), size: 42)
                                .onAppear { library.ensureLocalArtwork(for: track) }
                            VStack(alignment: .leading) {
                                Text(library.displayTitle(track)).foregroundStyle(.primary)
                                Text(library.displayArtist(track)).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: added ? "checkmark.circle.fill" : selecting ? (selected.contains(track.id) ? "checkmark.circle.fill" : "circle") : "plus.circle")
                        }
                    }
                    .disabled(added && (!selecting || !selected.contains(track.id)))
                }
            }
            .safeAreaInset(edge: .bottom) {
                if selecting {
                    Button("Xem trước \(selected.count) bài đã chọn") {
                        guard let snapshot = library.reviewedPlaylistAdd(playlistID: playlistID, selected: selected) else {
                            review = nil; message = "Playlist hoặc thư viện đã thay đổi, hay lựa chọn không hợp lệ. Hãy chọn lại."; return
                        }
                        review = snapshot
                    }
                    .buttonStyle(.borderedProminent).disabled(selected.isEmpty).padding()
                    .frame(maxWidth: .infinity).background(.ultraThinMaterial)
                }
            }
            .searchable(text: $query, prompt: "Tìm bài, nghệ sĩ, album hoặc tên tệp")
            .navigationTitle("Chọn bài hát")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) { Button("Xong") { dismiss() } }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(selecting ? "Hủy chọn nhiều" : "Chọn nhiều") {
                        selecting.toggle()
                        selected.removeAll()
                    }
                }
            }
            .onChange(of: selected) { _ in review = nil }
            .onChange(of: selecting) { _ in review = nil }
            .confirmationDialog("Thêm bài đã xem trước?", isPresented: $confirm, titleVisibility: .visible) {
                if let review = review {
                    Button("Thêm \(review.appended.count) bài") {
                        if library.applyReviewedPlaylistAdd(review) {
                            selected.removeAll(); message = "Đã thêm \(review.appended.count) bài. Có thể hoàn tác lần thêm gần nhất nếu playlist chưa đổi."
                        } else { message = "Playlist hoặc thư viện đã thay đổi, đang nhập/tải hoặc không lưu được; chưa thêm. Hãy xem trước lại." }
                        self.review = nil
                    }
                }
                Button("Hủy", role: .cancel) { }
            } message: { Text("Không sửa tệp nhạc; chỉ thêm tham chiếu vào cuối playlist.") }
            .alert("Thêm vào playlist", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("Đóng", role: .cancel) { message = nil }
            } message: { Text(message ?? "") }
        }
    }
}

struct AddToPlaylistView: View {
    @EnvironmentObject var library: LocalLibrary
    @Environment(\.dismiss) private var dismiss
    let track: Track?
    var body: some View {
        NavigationStack {
            List {
                if track?.stableID != nil {
                    Text("Playlist cục bộ chỉ lưu bài trên máy. Với bài máy chủ, hãy thêm vào playlist máy chủ hoặc tải bản sao về máy trước.").foregroundStyle(.secondary)
                } else if library.playlists.isEmpty { Text("Tạo playlist từ thư viện trước.").foregroundStyle(.secondary) }
                ForEach(library.playlists) { playlist in
                    Button {
                        if let track = track { library.add(track, to: playlist.id) }
                        dismiss()
                    } label: {
                        HStack {
                            Text(playlist.name)
                            Spacer()
                            if let track = track, playlist.trackIDs.contains(track.id) { Image(systemName: "checkmark") }
                        }
                    }.disabled(track == nil || track?.stableID != nil)
                }
            }
            .navigationTitle("Thêm vào playlist")
            .toolbar { Button("Đóng") { dismiss() } }
        }
    }
}


struct CoverThumbnail: View {
    let image: UIImage?
    let size: CGFloat
    var body: some View {
        Group {
            if let image = image { Image(uiImage: image).resizable().scaledToFill() }
            else { Image(systemName: "music.note").frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.purple.opacity(0.2)) }
        }.frame(width: size, height: size).clipShape(RoundedRectangle(cornerRadius: 10))
    }
}

struct LocalArtistGroup: Identifiable {
    let id: LocalArtistKey
    let tracks: [Track]
}

struct LocalArtistsView: View {
    @EnvironmentObject private var library: LocalLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    var body: some View {
        let needle = LibrarySearch.normalized(query)
        let groups = library.localArtistGroups().filter { LibrarySearch.matches(needle: needle, fields: [$0.id.displayName]) }
        NavigationStack {
            List {
                if groups.isEmpty { Text("Không tìm thấy nghệ sĩ.").foregroundStyle(.secondary) }
                ForEach(groups) { group in
                    NavigationLink {
                        LocalArtistDetail(key: group.id)
                            .onAppear { library.rememberSearchGroup(.artist(group.id), query: query) }
                    } label: {
                        HStack {
                            Image(systemName: "person.crop.circle").font(.title2).foregroundStyle(.secondary)
                            VStack(alignment: .leading) {
                                Text(group.id.displayName)
                                Text("\(group.tracks.count) bài").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .searchable(text: $query, prompt: "Tìm nghệ sĩ")
            .navigationTitle("Nghệ sĩ trên máy")
            .toolbar { Button("Đóng") { dismiss() } }
        }
    }
}

struct LocalArtistDetail: View {
    @EnvironmentObject private var library: LocalLibrary
    @State private var query = ""
    let key: LocalArtistKey
    var body: some View {
        let songs = library.localArtistGroups().first(where: { $0.id == key })?.tracks ?? []
        let needle = LibrarySearch.normalized(query)
        let filtered = songs.filter {
            LibrarySearch.matchesTrack(needle: needle, title: library.displayTitle($0), artist: library.displayArtist($0),
                                       album: library.displayAlbum($0), genre: library.effectiveGenre($0), filename: $0.id)
        }
        List {
            if !needle.isEmpty {
                Text("Đang hiện \(filtered.count)/\(songs.count) bài. Phát, trộn hoặc thêm vào hàng đợi chỉ dùng kết quả đang hiện.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if filtered.isEmpty { Text("Không có bài phù hợp.").foregroundStyle(.secondary) }
            if !filtered.isEmpty { CollectionPlaybackControls(tracks: filtered) }
            ForEach(filtered) { track in
            Button { library.play(track, in: filtered) } label: {
                HStack {
                    CoverThumbnail(image: library.artwork(for: track.id), size: 42)
                        .onAppear { library.ensureLocalArtwork(for: track) }
                    VStack(alignment: .leading) {
                        Text(library.displayTitle(track)).foregroundStyle(.primary)
                        Text(library.displayAlbum(track)).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            }
        }
        .searchable(text: $query, prompt: "Tìm bài, nghệ sĩ, album, thể loại hoặc tên tệp")
        .navigationTitle(key.displayName)
    }
}

struct LocalGenreGroup: Identifiable {
    let id: LocalGenreKey
    let tracks: [Track]
}

struct LocalGenresView: View {
    @EnvironmentObject private var library: LocalLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    var body: some View {
        let needle = LibrarySearch.normalized(query)
        let groups = library.localGenreGroups().filter { LibrarySearch.matches(needle: needle, fields: [$0.id.label]) }
        NavigationStack {
            List {
                if groups.isEmpty { Text("Không tìm thấy thể loại.").foregroundStyle(.secondary) }
                ForEach(groups) { group in
                    NavigationLink {
                        LocalGenreDetail(key: group.id)
                    } label: {
                        HStack {
                            Text(group.id.label)
                            Spacer()
                            Text("\(group.tracks.count) bài").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .searchable(text: $query, prompt: "Tìm thể loại")
            .navigationTitle("Thể loại trên máy")
            .toolbar { Button("Đóng") { dismiss() } }
        }
    }
}

struct LocalGenreDetail: View {
    @EnvironmentObject private var library: LocalLibrary
    @State private var query = ""
    let key: LocalGenreKey
    var body: some View {
        let songs = library.localGenreGroups().first(where: { $0.id == key })?.tracks ?? []
        let needle = LibrarySearch.normalized(query)
        let filtered = songs.filter {
            LibrarySearch.matchesTrack(needle: needle, title: library.displayTitle($0), artist: library.displayArtist($0),
                                       album: library.displayAlbum($0), genre: library.effectiveGenre($0), filename: $0.id)
        }
        List {
            if !needle.isEmpty {
                Text("Đang hiện \(filtered.count)/\(songs.count) bài. Phát, trộn hoặc thêm vào hàng đợi chỉ dùng kết quả đang hiện.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if filtered.isEmpty { Text("Không có bài phù hợp.").foregroundStyle(.secondary) }
            if !filtered.isEmpty { CollectionPlaybackControls(tracks: filtered) }
            ForEach(filtered) { track in
            Button { library.play(track, in: filtered) } label: {
                HStack {
                    CoverThumbnail(image: library.artwork(for: track.id), size: 42)
                        .onAppear { library.ensureLocalArtwork(for: track) }
                    VStack(alignment: .leading) {
                        Text(library.displayTitle(track)).foregroundStyle(.primary)
                        Text(library.displayArtist(track)).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            }
        }
        .searchable(text: $query, prompt: "Tìm bài, nghệ sĩ, album, thể loại hoặc tên tệp")
        .navigationTitle(key.label)
    }
}

struct LocalAlbumGroup: Identifiable {
    let id: AlbumGroupKey
    let tracks: [Track]
}

struct LocalAlbumsView: View {
    @EnvironmentObject private var library: LocalLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    var body: some View {
        let needle = LibrarySearch.normalized(query)
        let groups = library.localAlbumGroups().filter {
            LibrarySearch.matches(needle: needle, fields: [$0.id.displayName, $0.id.displayArtist])
        }
        NavigationStack {
            List {
                if groups.isEmpty { Text("Không tìm thấy album.").foregroundStyle(.secondary) }
                ForEach(groups) { group in
                    NavigationLink {
                        LocalAlbumDetail(key: group.id)
                            .onAppear { library.rememberSearchGroup(.album(group.id), query: query) }
                    } label: {
                        HStack {
                            CoverThumbnail(image: group.tracks.first.flatMap { library.artwork(for: $0.id) }, size: 52)
                                .onAppear { if let track = group.tracks.first { library.ensureLocalArtwork(for: track) } }
                            VStack(alignment: .leading) {
                                Text(group.id.displayName)
                                Text("\(group.id.displayArtist) · \(group.tracks.count) bài").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .searchable(text: $query, prompt: "Tìm album hoặc nghệ sĩ")
            .navigationTitle("Album trên máy")
            .toolbar { Button("Đóng") { dismiss() } }
        }
    }
}

struct LocalAlbumDetail: View {
    @EnvironmentObject private var library: LocalLibrary
    @State private var query = ""
    let key: AlbumGroupKey
    var body: some View {
        let albumTracks = library.localAlbumGroups().first(where: { $0.id == key })?.tracks ?? []
        let needle = LibrarySearch.normalized(query)
        let filtered = albumTracks.filter {
            LibrarySearch.matchesTrack(needle: needle, title: library.displayTitle($0), artist: library.displayArtist($0),
                                       album: library.displayAlbum($0), genre: library.effectiveGenre($0), filename: $0.id)
        }
        List {
            if !needle.isEmpty {
                Text("Đang hiện \(filtered.count)/\(albumTracks.count) bài. Phát, trộn hoặc thêm vào hàng đợi chỉ dùng kết quả đang hiện.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if filtered.isEmpty { Text("Không có bài phù hợp.").foregroundStyle(.secondary) }
            if !filtered.isEmpty { CollectionPlaybackControls(tracks: filtered) }
            ForEach(filtered) { track in
            Button { library.play(track, in: filtered) } label: {
                HStack {
                    CoverThumbnail(image: library.artwork(for: track.id), size: 42)
                        .onAppear { library.ensureLocalArtwork(for: track) }
                    VStack(alignment: .leading) {
                        Text(library.displayTitle(track)).foregroundStyle(.primary)
                        Text(library.displayArtist(track)).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            }
        }
        .searchable(text: $query, prompt: "Tìm bài, nghệ sĩ, album, thể loại hoặc tên tệp")
        .navigationTitle(key.displayName)
    }
}

struct RecentTracksView: View {
    @EnvironmentObject private var library: LocalLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var confirmClear = false
    var body: some View {
        let recent = library.recentTracks
        NavigationStack {
            List {
                if library.ambiguousLibraryIDCount > 0 {
                    Text("Bỏ qua \(library.ambiguousLibraryIDCount) ID bị trùng trong thư viện để tránh mở nhầm bài. Hãy làm mới và kiểm tra thư viện.")
                        .font(.footnote).foregroundStyle(.orange)
                }
                if !recent.isEmpty { CollectionPlaybackControls(tracks: recent) }
                if recent.isEmpty {
                    Text("Không có bài gần đây khả dụng hoặc có định danh duy nhất.").foregroundStyle(.secondary)
                }
                ForEach(recent) { track in
                    Button { library.play(track, in: recent); dismiss() } label: {
                        HStack {
                            CoverThumbnail(image: library.artwork(for: track.id), size: 42)
                                    .onAppear { library.ensureLocalArtwork(for: track) }
                            VStack(alignment: .leading) {
                                Text(library.displayTitle(track)).foregroundStyle(.primary)
                                Text(library.displayArtist(track)).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .onDelete { offsets in library.removeRecent(Set(offsets.map { recent[$0].id })) }
            }
            .navigationTitle("Phát gần đây")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) { Button("Đóng") { dismiss() } }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Xóa lịch sử", role: .destructive) { confirmClear = true }.disabled(library.recentIDs.isEmpty)
                }
            }
            .confirmationDialog("Xóa lịch sử phát?", isPresented: $confirmClear, titleVisibility: .visible) {
                Button("Xóa lịch sử", role: .destructive) { library.clearRecent() }
                Button("Hủy", role: .cancel) { }
            } message: { Text("Không xóa tệp nhạc hoặc playlist.") }
        }
    }
}
