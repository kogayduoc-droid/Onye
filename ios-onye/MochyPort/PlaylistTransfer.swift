import Foundation

struct PlaylistTransferPlan {
    let sourceID: UUID
    let targetID: UUID
    let sourceBefore: [String]
    let targetBefore: [String]
    let keepMissing: Bool
    let batchIndex: Int
    let selectedIDs: Set<String>?
    let notSelected: Int
    let availableInBatch: Set<String>
    let appended: [String]
    let duplicateCount: Int
    let missingSkipped: Int
    let missingIncluded: Int
    let beyondBatch: Int
    let beyondCapacity: Int
}

enum PlaylistTransfer {
    static func make(source: LocalPlaylist, target: LocalPlaylist, available: Set<String>, keepMissing: Bool, batchIndex: Int = 0, selectedIDs: Set<String>? = nil) -> PlaylistTransferPlan? {
        func valid(_ ids: [String]) -> Bool {
            ids.count <= PlaylistPolicy.maximumTracks && Set(ids).count == ids.count &&
            ids.allSatisfy { !$0.isEmpty && $0.utf8.count <= PlaylistPolicy.maximumTrackIDBytes }
        }
        guard source.id != target.id, valid(source.trackIDs), valid(target.trackIDs) else { return nil }
        let maxIndex = max(0, (source.trackIDs.count - 1) / PlaylistPolicy.maximumAddBatch)
        guard (0...maxIndex).contains(batchIndex) else { return nil }
        let batch = Array(source.trackIDs.dropFirst(batchIndex * PlaylistPolicy.maximumAddBatch).prefix(PlaylistPolicy.maximumAddBatch))
        if let selected = selectedIDs {
            guard !selected.isEmpty, selected.isSubset(of: Set(batch)) else { return nil }
        }
        let candidates = batch.filter { selectedIDs?.contains($0) ?? true }
        let present = Set(batch.filter { available.contains($0) })
        let existing = Set(target.trackIDs)
        var added: [String] = []
        var duplicates = 0, missingSkipped = 0, missingIncluded = 0, capacity = 0
        for id in candidates {
            if existing.contains(id) { duplicates += 1; continue }
            let missing = !present.contains(id)
            if missing && !keepMissing { missingSkipped += 1; continue }
            if target.trackIDs.count + added.count >= PlaylistPolicy.maximumTracks { capacity += 1; continue }
            added.append(id)
            if missing { missingIncluded += 1 }
        }
        return PlaylistTransferPlan(sourceID: source.id, targetID: target.id, sourceBefore: source.trackIDs,
                                    targetBefore: target.trackIDs, keepMissing: keepMissing, batchIndex: batchIndex, selectedIDs: selectedIDs,
                                    notSelected: batch.count - candidates.count, availableInBatch: present,
                                    appended: added, duplicateCount: duplicates, missingSkipped: missingSkipped,
                                    missingIncluded: missingIncluded, beyondBatch: source.trackIDs.count - batch.count,
                                    beyondCapacity: capacity)
    }

    static func stillValid(_ plan: PlaylistTransferPlan, source: LocalPlaylist, target: LocalPlaylist, available: Set<String>) -> Bool {
        guard source.id == plan.sourceID, target.id == plan.targetID, source.trackIDs == plan.sourceBefore,
              target.trackIDs == plan.targetBefore,
              let current = make(source: source, target: target, available: available, keepMissing: plan.keepMissing, batchIndex: plan.batchIndex, selectedIDs: plan.selectedIDs) else { return false }
        return current.notSelected == plan.notSelected && current.availableInBatch == plan.availableInBatch && current.appended == plan.appended &&
            current.duplicateCount == plan.duplicateCount && current.missingSkipped == plan.missingSkipped &&
            current.missingIncluded == plan.missingIncluded && current.beyondBatch == plan.beyondBatch &&
            current.beyondCapacity == plan.beyondCapacity
    }
}
