import Foundation

enum ListeningRecapExport {
    /// Bản chụp chỉ chứa các nhóm top 20 và thống kê hiện có; UTF-8 BOM cho bảng tính.
    static func encode(_ recap: ListeningRecap) -> Data? {
        let formatter = ISO8601DateFormatter()
        let snapshot = formatter.string(from: recap.generatedAt)
        var result = Data([0xef, 0xbb, 0xbf])
        result.append(Data("loai,ten,ten_co_that,nghe_si_album,nghe_si_co_that,luot,bai,lan_ghi_gan_nhat_utc,chup_luc_utc,thong_ke_tep_thieu\r\n".utf8))
        func append(_ values: [String]) -> Bool {
            let line = Data((values.map(ListeningReport.cell).joined(separator: ",") + "\r\n").utf8)
            guard line.count <= ListeningReport.maximumBytes - result.count else { return false }
            result.append(line)
            return true
        }
        for item in recap.artists {
            let known: String
            switch item.id { case .known: known = "yes"; case .unknown: known = "no" }
            let last = item.lastListen.map { formatter.string(from: Date(timeIntervalSince1970: $0)) } ?? ""
            guard append(["nghe_si", item.id.displayName, known, "", "", String(item.plays), String(item.songs), last, snapshot, String(recap.missingCountEntries)]) else { return nil }
        }
        for item in recap.albums {
            let last = item.lastListen.map { formatter.string(from: Date(timeIntervalSince1970: $0)) } ?? ""
            guard append(["album", item.id.displayName, item.id.name == nil ? "no" : "yes", item.id.displayArtist,
                          item.id.artist == nil ? "no" : "yes", String(item.plays), String(item.songs), last, snapshot, String(recap.missingCountEntries)]) else { return nil }
        }
        return result
    }
}
