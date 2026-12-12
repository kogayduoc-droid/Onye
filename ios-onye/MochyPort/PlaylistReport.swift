import Foundation

struct PlaylistReportRow {
    let filename: String
    let title: String
    let artist: String
    let album: String
    let available: Bool
}

enum PlaylistReport {
    static let maximumBytes = 10_000_000
    static func encode(_ rows: [PlaylistReportRow]) -> Data? {
        guard rows.count <= PlaylistPolicy.maximumTracks else { return nil }
        var data = Data([0xef, 0xbb, 0xbf])
        data.append(Data("thu_tu,ten_tep,ten_bai,nghe_si,album,co_tren_may\r\n".utf8))
        for (index, row) in rows.enumerated() {
            guard [row.filename, row.title, row.artist, row.album].allSatisfy({ $0.utf8.count <= 8_000 }) else { return nil }
            let fields = [String(index + 1), ListeningReport.cell(row.filename), ListeningReport.cell(row.title),
                          ListeningReport.cell(row.artist), ListeningReport.cell(row.album), row.available ? "yes" : "no"]
            let line = Data((fields.joined(separator: ",") + "\r\n").utf8)
            guard line.count <= maximumBytes - data.count else { return nil }
            data.append(line)
        }
        return data
    }
}
