import Foundation

enum PlaylistCompareOperation: String, CaseIterable, Identifiable {
    case union = "Gộp A và B"
    case intersection = "Chung A và B"
    case onlyA = "Chỉ trong A"
    case onlyB = "Chỉ trong B"
    var id: String { rawValue }
}

struct PlaylistComparePlan {
    let sourceA: UUID
    let sourceB: UUID
    let beforeA: [String]
    let beforeB: [String]
    let operation: PlaylistCompareOperation
    let keepMissing: Bool
    let result: [String]
    let raw: [String]
    let missingIDs: Set<String>
    let generatedAt: Date
    let common: Int
    let onlyA: Int
    let onlyB: Int
    let missing: Int
    let excludedMissing: Int
}

enum PlaylistCompare {
    static func make(a: LocalPlaylist, b: LocalPlaylist, operation: PlaylistCompareOperation,
                     keepMissing: Bool, available: Set<String>, ambiguous: Set<String> = []) -> PlaylistComparePlan? {
        func valid(_ ids: [String]) -> Bool {
            ids.count <= PlaylistPolicy.maximumTracks && Set(ids).count == ids.count &&
            ids.allSatisfy { !$0.isEmpty && $0.utf8.count <= PlaylistPolicy.maximumTrackIDBytes }
        }
        guard a.id != b.id, valid(a.trackIDs), valid(b.trackIDs) else { return nil }
        let setA = Set(a.trackIDs), setB = Set(b.trackIDs)
        let common = a.trackIDs.filter { setB.contains($0) }.count
        let onlyA = a.trackIDs.count - common
        let onlyB = b.trackIDs.count - common
        let raw: [String]
        switch operation {
        case .union: raw = a.trackIDs + b.trackIDs.filter { !setA.contains($0) }
        case .intersection: raw = a.trackIDs.filter { setB.contains($0) }
        case .onlyA: raw = a.trackIDs.filter { !setB.contains($0) }
        case .onlyB: raw = b.trackIDs.filter { !setA.contains($0) }
        }
        // ID mơ hồ không phải tệp thiếu: không tự gỡ hoặc tạo tham chiếu mới cho nó.
        guard ambiguous.isDisjoint(with: raw) else { return nil }
        let missingIDs = Set(raw.filter { !available.contains($0) })
        let missing = missingIDs.count
        let result = keepMissing ? raw : raw.filter { available.contains($0) }
        guard result.count <= PlaylistPolicy.maximumTracks else { return nil }
        return PlaylistComparePlan(sourceA: a.id, sourceB: b.id, beforeA: a.trackIDs, beforeB: b.trackIDs,
                                   operation: operation, keepMissing: keepMissing, result: result, raw: raw,
                                   missingIDs: missingIDs, generatedAt: Date(), common: common,
                                   onlyA: onlyA, onlyB: onlyB, missing: missing, excludedMissing: keepMissing ? 0 : missing)
    }

    static func stillValid(_ plan: PlaylistComparePlan, a: LocalPlaylist, b: LocalPlaylist, available: Set<String>, ambiguous: Set<String> = []) -> Bool {
        guard a.id == plan.sourceA, b.id == plan.sourceB, a.trackIDs == plan.beforeA, b.trackIDs == plan.beforeB,
              let current = make(a: a, b: b, operation: plan.operation, keepMissing: plan.keepMissing, available: available, ambiguous: ambiguous) else { return false }
        return current.result == plan.result && current.missingIDs == plan.missingIDs
    }
}
