import Foundation
import XCTest
@testable import Onye

final class CSVPlaylistImportTests: XCTestCase {
    func testQuotesCommasAndCRLF() throws {
        let csv = "\u{FEFF}artist,title\r\n\"Artist, Inc.\",\"Hello \"\"World\"\"\"\r\nOther,Song\r\n"
        let table = try CSVPlaylistImport.parse(Data(csv.utf8))
        XCTAssertEqual(table.columns, 2)
        XCTAssertEqual(table.rows.count, 3)
        XCTAssertEqual(table.rows[1], ["Artist, Inc.", "Hello \"World\""])
        let entries = try XCTUnwrap(CSVPlaylistImport.metadata(table, title: 1, artist: 0, hasHeader: true))
        XCTAssertEqual(entries.entries.count, 2)
        XCTAssertEqual(entries.entries[0], M3UExtendedEntry(artist: "Artist, Inc.", title: "Hello \"World\""))
    }
    func testMultilineAndMissingCells() throws {
        let table = try CSVPlaylistImport.parse(Data("title,artist\n\"Long\nTitle\",Singer\nOnly one\n".utf8))
        XCTAssertEqual(table.rows[1][0], "Long\nTitle")
        let input = try XCTUnwrap(CSVPlaylistImport.metadata(table, title: 0, artist: 1, hasHeader: true))
        XCTAssertEqual(input.entries.count, 1)
        XCTAssertEqual(input.invalidCount, 1)
        XCTAssertNil(CSVPlaylistImport.metadata(table, title: 1, artist: 1, hasHeader: true))
    }
    func testMalformedAndLimitFailures() {
        XCTAssertThrowsError(try CSVPlaylistImport.parse(Data("\"unclosed".utf8)))
        XCTAssertThrowsError(try CSVPlaylistImport.parse(Data("\"bad\"tail,other".utf8)))
        XCTAssertThrowsError(try CSVPlaylistImport.parse(Data([0xff])))
        XCTAssertThrowsError(try CSVPlaylistImport.parse(Data(repeating: 65, count: 2_000_001)))
        XCTAssertThrowsError(try CSVPlaylistImport.parse(Data(Array(repeating: "a", count: 51).joined(separator: ",").utf8)))
    }
    func testColumnSuggestionsRequireUniqueKnownHeaders() throws {
        let table = try CSVPlaylistImport.parse(Data("thu_tu,ten_tep,ten_bai,nghe_si,album\n1,a.mp3,Title,Artist,X".utf8))
        let suggestions = CSVPlaylistImport.suggestedColumns(table)
        XCTAssertEqual(suggestions.filename, 1)
        XCTAssertEqual(suggestions.title, 2)
        XCTAssertEqual(suggestions.artist, 3)
        let ambiguous = try CSVPlaylistImport.parse(Data("filename,file_name,title,artist\na,b,c,d".utf8))
        XCTAssertNil(CSVPlaylistImport.suggestedColumns(ambiguous).filename)
        XCTAssertEqual(CSVPlaylistImport.suggestedColumns(ambiguous).title, 2)
    }
    func testOnyeReportFilenamesRoundTripWithOptInProtectionReversal() throws {
        let rows = [PlaylistReportRow(filename: "=song.mp3", title: "Title", artist: "Artist", album: "", available: true),
                    PlaylistReportRow(filename: "missing.mp3", title: "", artist: "", album: "", available: false)]
        let data = try XCTUnwrap(PlaylistReport.encode(rows))
        let table = try CSVPlaylistImport.parse(data)
        let off = try XCTUnwrap(CSVPlaylistImport.filenames(table, column: 1, hasHeader: true, available: ["=song.mp3"], keepMissing: true, undoSpreadsheetProtection: false))
        XCTAssertEqual(off.names, ["'=song.mp3", "missing.mp3"])
        let on = try XCTUnwrap(CSVPlaylistImport.filenames(table, column: 1, hasHeader: true, available: ["=song.mp3"], keepMissing: true, undoSpreadsheetProtection: true))
        XCTAssertEqual(on.names, ["=song.mp3", "missing.mp3"])
        XCTAssertEqual(on.availableCount, 1)
        XCTAssertEqual(on.missingCount, 1)
        let omit = try XCTUnwrap(CSVPlaylistImport.filenames(table, column: 1, hasHeader: true, available: ["=song.mp3"], keepMissing: false, undoSpreadsheetProtection: true))
        XCTAssertEqual(omit.included, ["=song.mp3"])
    }
    func testFilenameModeRejectsPathsDeduplicatesAndPreservesLiteralApostrophe() throws {
        let table = try CSVPlaylistImport.parse(Data("name\na.mp3\na.mp3\n../bad.mp3\n'normal.mp3\n".utf8))
        let plan = try XCTUnwrap(CSVPlaylistImport.filenames(table, column: 0, hasHeader: true, available: ["a.mp3"], keepMissing: true, undoSpreadsheetProtection: true))
        XCTAssertEqual(plan.names, ["a.mp3", "'normal.mp3"])
        XCTAssertEqual(plan.invalidCount, 1)
        XCTAssertEqual(plan.duplicateCount, 1)
    }
    func testMetadataProtectionReversalIsExplicit() throws {
        let table = try CSVPlaylistImport.parse(Data("title,artist\n'=Title,'+Artist\n".utf8))
        let off = try XCTUnwrap(CSVPlaylistImport.metadata(table, title: 0, artist: 1, hasHeader: true))
        let on = try XCTUnwrap(CSVPlaylistImport.metadata(table, title: 0, artist: 1, hasHeader: true, undoSpreadsheetProtection: true))
        XCTAssertEqual(off.entries.first?.title, "'=Title")
        XCTAssertEqual(on.entries.first?.title, "=Title")
        XCTAssertEqual(on.entries.first?.artist, "+Artist")
    }
    func testMetadataMatchingUsesOnlyUniqueLocalResults() throws {
        let table = try CSVPlaylistImport.parse(Data("artist,title\nSinger,Song\nSinger,Song\nSinger,Missing".utf8))
        let input = try XCTUnwrap(CSVPlaylistImport.metadata(table, title: 1, artist: 0, hasHeader: true))
        let tracks = [M3UMetadataTrack(id: "song.mp3", title: "Song", artist: "Singer")]
        let plan = try XCTUnwrap(M3UMetadataImport.resolve(input, tracks: tracks))
        XCTAssertEqual(plan.ids, ["song.mp3"])
        XCTAssertEqual(plan.duplicates, 1)
        XCTAssertEqual(plan.missing, 1)
    }
    func testFilenamePreviewSeparatesAmbiguousAndNeverKeepsItAsMissing() throws {
        let table = try CSVPlaylistImport.parse(Data("name\na.mp3\nambiguous.mp3\nmissing.mp3\n".utf8))
        for keep in [true, false] {
            let plan = try XCTUnwrap(CSVPlaylistImport.filenames(table, column: 0, hasHeader: true,
                available: ["a.mp3", "ambiguous.mp3"], keepMissing: keep,
                undoSpreadsheetProtection: false, ambiguous: ["ambiguous.mp3"]))
            XCTAssertEqual(plan.ambiguousCount, 1)
            XCTAssertEqual(plan.missingCount, 1)
            XCTAssertEqual(plan.availableCount, 1)
            XCTAssertEqual(plan.included, keep ? ["a.mp3", "missing.mp3"] : ["a.mp3"])
        }
    }

    func testFilenamePreviewDetectsAvailabilitySwapWithSameCount() throws {
        let table = try CSVPlaylistImport.parse(Data("name\na.mp3\nb.mp3\n".utf8))
        let first = try XCTUnwrap(CSVPlaylistImport.filenames(table, column: 0, hasHeader: true,
            available: ["a.mp3"], keepMissing: true, undoSpreadsheetProtection: false))
        let second = try XCTUnwrap(CSVPlaylistImport.filenames(table, column: 0, hasHeader: true,
            available: ["b.mp3"], keepMissing: true, undoSpreadsheetProtection: false))
        XCTAssertEqual(first.included, second.included)
        XCTAssertEqual(first.availableCount, second.availableCount)
        XCTAssertNotEqual(first, second)
    }

}
