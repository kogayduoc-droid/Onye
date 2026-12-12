import Foundation

struct PlaybackPreferencesBackup: Codable, Equatable {
    let speed: Float
    let pitchMode: String
    let jumpSeconds: Int
    let replayGainMode: String
    let volumePercent: Int
    let sleepFade: Bool
    let lyricAutoFollow: Bool
    let lyricWordHighlight: Bool
    let librarySort: String

    var isValid: Bool {
        PlaybackSpeed.valid(speed) && PlaybackPitchMode(rawValue: pitchMode) != nil &&
        PlaybackJumpPolicy.supportedIntervals.contains(jumpSeconds) && ReplayGainMode(rawValue: replayGainMode) != nil &&
        (0...100).contains(volumePercent) && LibrarySort(rawValue: librarySort) != nil
    }
}
