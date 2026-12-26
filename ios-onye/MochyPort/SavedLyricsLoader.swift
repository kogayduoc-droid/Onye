// Onye iOS is a port of Mochy Music by realidkroo: https://github.com/realidkroo/Mochy-Music
import Foundation
import CoreGraphics

struct SavedLyricsSnapshot: Equatable {
    let trackID: String
    let lines: [LyricLine]
    let isTimed: Bool
    let timingOffset: Double

    static func empty(trackID: String) -> SavedLyricsSnapshot {
        SavedLyricsSnapshot(trackID: trackID, lines: [], isTimed: true, timingOffset: 0)
    }

    static func == (lhs: SavedLyricsSnapshot, rhs: SavedLyricsSnapshot) -> Bool {
        lhs.trackID == rhs.trackID &&
        lhs.isTimed == rhs.isTimed &&
        lhs.timingOffset == rhs.timingOffset &&
        lhs.lines.count == rhs.lines.count &&
        zip(lhs.lines, rhs.lines).allSatisfy { $0.id == $1.id && $0.time == $1.time && $0.text == $1.text }
    }
}

enum SavedLyricsLoader {
    static func storageKey(_ trackID: String) -> String {
        "onye.lrc." + Data(trackID.utf8).base64EncodedString()
    }

    static func offsetKey(_ trackID: String) -> String {
        "onye.lrc.offset." + Data(trackID.utf8).base64EncodedString()
    }

    static func clampOffset(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        return min(30, max(-30, value))
    }

    static func load(trackID: String, defaults: UserDefaults = .standard) -> SavedLyricsSnapshot {
        let offset = clampOffset(defaults.double(forKey: offsetKey(trackID)))
        guard let raw = defaults.string(forKey: storageKey(trackID)) else {
            return SavedLyricsSnapshot(trackID: trackID, lines: [], isTimed: true, timingOffset: offset)
        }
        let marker = LyricsImport.plainMarker
        if raw.hasPrefix(marker) {
            let lines = LyricsImport.plainLines(String(raw.dropFirst(marker.count)))
            return SavedLyricsSnapshot(trackID: trackID, lines: lines, isTimed: false, timingOffset: 0)
        }
        let lines = LRCParser.parse(raw)
        return SavedLyricsSnapshot(trackID: trackID, lines: lines, isTimed: true, timingOffset: offset)
    }

    static func saveOffset(_ value: Double, trackID: String, defaults: UserDefaults = .standard) -> Double {
        let clamped = clampOffset(value)
        defaults.set(clamped, forKey: offsetKey(trackID))
        return clamped
    }

    static func clampedSeekTarget(lineTime: Double, offset: Double, duration: Double) -> Double? {
        guard lineTime.isFinite, offset.isFinite, duration.isFinite, duration > 0 else { return nil }
        return min(duration, max(0, lineTime - offset))
    }
}

enum ArcSeekGeometry {
    static func point(t: Double, start: CGPoint, control: CGPoint, end: CGPoint) -> CGPoint {
        let u = min(1, max(0, t.isFinite ? t : 0))
        let oneMinus = 1 - u
        let x = oneMinus * oneMinus * start.x + 2 * oneMinus * u * control.x + u * u * end.x
        let y = oneMinus * oneMinus * start.y + 2 * oneMinus * u * control.y + u * u * end.y
        return CGPoint(x: x, y: y)
    }

    static func progress(for locationX: CGFloat, startX: CGFloat, endX: CGFloat) -> Double {
        let span = endX - startX
        guard span > 1 else { return 0 }
        return min(1, max(0, Double((locationX - startX) / span)))
    }

    static func vinylDegrees(position: Double, reduceMotion: Bool) -> Double {
        guard !reduceMotion, position.isFinite, position >= 0 else { return 0 }
        // ~18 độ/giây (20 giây mỗi vòng) cho cảm giác đĩa than êm mắt.
        return (position * 18.0).truncatingRemainder(dividingBy: 360.0)
    }
}
