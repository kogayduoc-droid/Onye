import XCTest
@testable import Onye

final class LibraryOperationPolicyTests: XCTestCase {
    func testRestoreRequiresAllOperationsIdle() {
        for importing in [false, true] {
            for downloading in [false, true] {
                for bulk in [false, true] {
                    XCTAssertEqual(LibraryOperationPolicy.canRestore(isImporting: importing, isDownloading: downloading, isBulkDownloading: bulk), !importing && !downloading && !bulk)
                }
            }
        }
    }
    func testImportAndDownloadAreMutuallyExcluded() {
        for importing in [false, true] {
            for downloading in [false, true] {
                for bulk in [false, true] {
                    let expected = !importing && !downloading && !bulk
                    XCTAssertEqual(LibraryOperationPolicy.canBeginImport(isImporting: importing, isDownloading: downloading, isBulkDownloading: bulk), expected)
                    XCTAssertEqual(LibraryOperationPolicy.canBeginBulk(isImporting: importing, isDownloading: downloading, isBulkDownloading: bulk), expected)
                }
                XCTAssertEqual(LibraryOperationPolicy.canBeginDownload(isImporting: importing, isDownloading: downloading), !importing && !downloading)
            }
        }
    }
    func testOnlyOneBatchAndNoActiveSingleDownload() {
        XCTAssertTrue(LibraryOperationPolicy.canBeginBulk(isImporting: false, isDownloading: false, isBulkDownloading: false))
        XCTAssertFalse(LibraryOperationPolicy.canBeginBulk(isImporting: false, isDownloading: true, isBulkDownloading: false))
        XCTAssertFalse(LibraryOperationPolicy.canBeginBulk(isImporting: false, isDownloading: false, isBulkDownloading: true))
    }
    func testManualRefreshRequiresAllOperationsIdle() {
        for importing in [false, true] {
            for downloading in [false, true] {
                for bulk in [false, true] {
                    XCTAssertEqual(LibraryOperationPolicy.canManuallyRefresh(isImporting: importing, isDownloading: downloading, isBulkDownloading: bulk), !importing && !downloading && !bulk)
                }
            }
        }
    }

}
