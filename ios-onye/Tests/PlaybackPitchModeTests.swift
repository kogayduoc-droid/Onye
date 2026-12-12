import AVFoundation
import XCTest
@testable import Onye

final class PlaybackPitchModeTests: XCTestCase {
    func testStoredValueFallbackAndKnownModes() {
        XCTAssertEqual(PlaybackPitchMode.fromStored(nil), .system)
        XCTAssertEqual(PlaybackPitchMode.fromStored("invalid"), .system)
        for mode in PlaybackPitchMode.allCases { XCTAssertEqual(PlaybackPitchMode.fromStored(mode.rawValue), mode) }
    }
    func testMapsOnlySupportedAlgorithms() {
        XCTAssertNil(PlaybackPitchMode.system.algorithm)
        XCTAssertEqual(PlaybackPitchMode.music.algorithm, .spectral)
        XCTAssertEqual(PlaybackPitchMode.voice.algorithm, .timeDomain)
        XCTAssertEqual(PlaybackPitchMode.varispeed.algorithm, .varispeed)
    }
}
