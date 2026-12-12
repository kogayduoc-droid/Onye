import Foundation
import AVFoundation
import XCTest
@testable import Onye

final class LocalAudioDetailsTests: XCTestCase {
    func testFourCCAndNumericLimits() {
        XCTAssertEqual(LocalAudioDetailsReader.fourCC(0x6c70636d), "lpcm")
        XCTAssertEqual(LocalAudioDetailsReader.fourCC(0x61616320), "aac")
        XCTAssertEqual(LocalAudioDetailsReader.fourCC(0x00000001), "0x00000001")
        XCTAssertEqual(LocalAudioDetailsReader.positive(44_100, maximum: 1_000_000), 44_100)
        XCTAssertNil(LocalAudioDetailsReader.positive(.infinity, maximum: 100))
        XCTAssertNil(LocalAudioDetailsReader.positive(0, maximum: 100))
    }
    func testReaderRejectsRemoteURLWithoutOpeningIt() async throws {
        let result = try await LocalAudioDetailsReader.read(URL(string: "https://example.com/audio.mp3")!)
        XCTAssertNil(result)
    }
    func testLocalPCMMetadata() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".caf")
        defer { try? FileManager.default.removeItem(at: url) }
        let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2))
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 512))
        buffer.frameLength = 512
        do {
            let file = try AVAudioFile(forWriting: url, settings: format.settings)
            try file.write(from: buffer)
        }
        let loaded = try await LocalAudioDetailsReader.read(url)
        let details = try XCTUnwrap(loaded)
        XCTAssertEqual(details.codec, "lpcm")
        XCTAssertEqual(details.channels, 2)
        XCTAssertEqual(details.sampleRate, 44_100)
        XCTAssertGreaterThanOrEqual(details.audioTrackCount, 1)
    }
}
