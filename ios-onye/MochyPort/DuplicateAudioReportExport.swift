import Foundation

enum DuplicateAudioReportExport {
    static let maximumBytes = 10_000_000
    /// Xuất bản chụp, không xuất giá trị hash hoặc đường dẫn tuyệt đối.
    static func csv(_ report: DuplicateAudioReport, generatedAt: Date) -> Data? {
        guard report.groups.count <= DuplicateAudioScanner.maximumFiles else { return nil }
        let date = ISO8601DateFormatter().string(from: generatedAt)
        var data = Data([0xef, 0xbb, 0xbf])
        data.append(Data("nhom,ten_tep,kich_thuoc_byte,chup_luc_utc,da_xet,da_hash,loi,qua_lon,chua_xu_ly,da_huy\r\n".utf8))
        var rows = 0
        for (index, group) in report.groups.enumerated() {
            guard group.size > 0, group.filenames.count >= 2 else { return nil }
            for filename in group.filenames {
                rows += 1
                guard rows <= DuplicateAudioScanner.maximumFiles, !filename.isEmpty, filename.utf8.count <= 8_000 else { return nil }
                let fields = [String(index + 1), filename, String(group.size), date, String(report.checked), String(report.hashed),
                              String(report.unreadable), String(report.sizeLimitSkipped), String(report.unprocessed), report.cancelled ? "yes" : "no"]
                let row = Data((fields.map(ListeningReport.cell).joined(separator: ",") + "\r\n").utf8)
                guard row.count <= maximumBytes - data.count else { return nil }
                data.append(row)
            }
        }
        return data
    }
}
