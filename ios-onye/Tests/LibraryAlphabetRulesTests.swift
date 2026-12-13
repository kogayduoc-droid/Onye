import XCTest
@testable import Onye

final class LibraryAlphabetRulesTests: XCTestCase {
    func testVietnameseAccentsCaseAndWhitespace() {
        XCTAssertEqual(LibraryAlphabetRules.section(title: "  Ánh sáng"), "A")
        XCTAssertEqual(LibraryAlphabetRules.section(title: "đêm"), "D")
        XCTAssertEqual(LibraryAlphabetRules.section(title: "Đêm"), "D")
        XCTAssertEqual(LibraryAlphabetRules.section(title: "  bầu trời"), "B")
    }

    func testSymbolsAndNonLatinTitles() {
        XCTAssertEqual(LibraryAlphabetRules.section(title: ""), "#")
        XCTAssertEqual(LibraryAlphabetRules.section(title: "123"), "#")
        XCTAssertEqual(LibraryAlphabetRules.section(title: "🎵 bài hát"), "#")
        XCTAssertTrue(LibraryAlphabetRules.section(title: "東京").hasPrefix("漢 · "))
    }

    func testHanIndexKeepsChineseAndJapaneseKanjiSeparate() {
        XCTAssertEqual(LibraryAlphabetRules.section(title: "中文"), "漢 · Z")
        XCTAssertEqual(LibraryAlphabetRules.section(title: "中華"), "漢 · Z")
        XCTAssertEqual(LibraryAlphabetRules.section(title: "上海"), "漢 · S")
        XCTAssertEqual(LibraryAlphabetRules.section(title: "東京の歌"), "漢 · Nhật")
        XCTAssertEqual(LibraryAlphabetRules.section(title: "東京ﾉ歌"), "漢 · Nhật")
        XCTAssertNotEqual(LibraryAlphabetRules.section(title: "中文"), LibraryAlphabetRules.section(title: "Zoo"))
    }

    func testJapaneseKanaRowsAndWidth() {
        XCTAssertEqual(LibraryAlphabetRules.section(title: "さくら"), "さ")
        XCTAssertEqual(LibraryAlphabetRules.section(title: "サクラ"), "さ")
        XCTAssertEqual(LibraryAlphabetRules.section(title: "ｻｸﾗ"), "さ")
        XCTAssertEqual(LibraryAlphabetRules.section(title: "がっこう"), "か")
        XCTAssertEqual(LibraryAlphabetRules.section(title: "ゔ"), "あ")
        XCTAssertEqual(LibraryAlphabetRules.section(title: "ゕ"), "か")
    }

    func testKoreanInitialGroups() {
        XCTAssertEqual(LibraryAlphabetRules.section(title: "가요"), "가")
        XCTAssertEqual(LibraryAlphabetRules.section(title: "까치"), "가")
        XCTAssertEqual(LibraryAlphabetRules.section(title: "나무"), "나")
        XCTAssertEqual(LibraryAlphabetRules.section(title: "ㄲ"), "가")
        XCTAssertEqual(LibraryAlphabetRules.section(title: "ㅎ"), "하")
        XCTAssertEqual(LibraryAlphabetRules.section(title: "힣"), "하")
    }

    func testSortOrdersScriptsAndSpecificKanaHangulRows() {
        let expected = ["A", "B", "#", "あ", "か", "わ", "漢 · Nhật", "가", "나", "하", "漢 · A", "漢 · Z", "Ж", "Α", "ا", "א", "ก", "अ"]
        let input = Array(expected.reversed())
        XCTAssertEqual(input.sorted(by: LibraryAlphabetRules.less), expected)
        for key in expected { XCTAssertFalse(LibraryAlphabetRules.less(key, key)) }
        for i in expected.indices {
            for j in expected.indices where i < j {
                XCTAssertTrue(LibraryAlphabetRules.less(expected[i], expected[j]), "\(expected[i]) < \(expected[j])")
                XCTAssertFalse(LibraryAlphabetRules.less(expected[j], expected[i]))
            }
        }
    }
    func testOrderingRemainsTransitiveWithUnknownLabels() {
        let labels = ["A", "#", "あ", "か", "漢 · Nhật", "ㇰ", "가", "나", "ᄔ", "漢 · Z", "Ж"]
        for a in labels {
            for b in labels where LibraryAlphabetRules.less(a, b) {
                for c in labels where LibraryAlphabetRules.less(b, c) {
                    XCTAssertTrue(LibraryAlphabetRules.less(a, c), "\(a), \(b), \(c)")
                }
            }
        }
    }

}
