import Foundation

struct PlaylistCompareRow: Identifiable {
    let id: String
    let originalIndex: Int
    let belongsA: Bool
    let belongsB: Bool
    let missing: Bool
    let included: Bool
}

enum PlaylistCompareDetail {
    static let maximumRows = 100_000
    static let maximumBytes = 10_000_000

    static func rows(_ plan: PlaylistComparePlan) -> [PlaylistCompareRow] {
        let a = Set(plan.beforeA), b = Set(plan.beforeB)
        return plan.raw.enumerated().map { index, id in
            let missing = plan.missingIDs.contains(id)
            return PlaylistCompareRow(id: id, originalIndex: index + 1, belongsA: a.contains(id),
                                      belongsB: b.contains(id), missing: missing,
                                      included: plan.keepMissing || !missing)
        }
    }

    static func csv(plan: PlaylistComparePlan, rows: [PlaylistCompareRow]) -> Data? {
        guard rows.count <= maximumRows, rows.count == plan.raw.count else { return nil }
        let a = Set(plan.beforeA), b = Set(plan.beforeB)
        let date = ISO8601DateFormatter().string(from: plan.generatedAt)
        var data = Data([0xef, 0xbb, 0xbf])
        data.append(Data("thu_tu_truoc_khi_bo_thieu,ten_tep,trong_A,trong_B,thieu_tep,duoc_giu,nguon_A_id,nguon_B_id,phep_so_sanh,chup_luc_utc\r\n".utf8))
        for (index, row) in rows.enumerated() {
            // Không xuất một tập kết quả sai thứ tự hoặc bị lọc dưới nhãn báo cáo đầy đủ.
            guard row.id == plan.raw[index], row.originalIndex == index + 1,
                  row.id.utf8.count <= PlaylistPolicy.maximumTrackIDBytes,
                  row.belongsA == a.contains(row.id), row.belongsB == b.contains(row.id),
                  row.missing == plan.missingIDs.contains(row.id),
                  row.included == (plan.keepMissing || !row.missing) else { return nil }
            let values = [String(row.originalIndex), row.id, row.belongsA ? "yes" : "no", row.belongsB ? "yes" : "no",
                          row.missing ? "yes" : "no", row.included ? "yes" : "no", plan.sourceA.uuidString,
                          plan.sourceB.uuidString, plan.operation.rawValue, date]
            let line = Data((values.map(ListeningReport.cell).joined(separator: ",") + "\r\n").utf8)
            guard line.count <= maximumBytes - data.count else { return nil }
            data.append(line)
        }
        return data
    }
}
