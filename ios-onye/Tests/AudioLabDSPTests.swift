import XCTest
@testable import Onye

final class AudioLabDSPTests: XCTestCase {
    func testSettingsClampAndBypass() {
        XCTAssertEqual(AudioLabSettings.clampGain(9.5), 4.0)
        XCTAssertEqual(AudioLabSettings.clampGain(-12.0), -4.0)
        XCTAssertEqual(AudioLabSettings.clampGain(.nan), 0.0)

        var settings = AudioLabSettings()
        XCTAssertTrue(settings.isBypassed)

        settings.bandGainsDB[0] = 2.5
        XCTAssertFalse(settings.isBypassed)

        settings.enabled = false
        XCTAssertTrue(settings.isBypassed)
    }

    func testPresetsHaveFiveBandsInBounds() {
        for preset in AudioLabPreset.allCases {
            XCTAssertEqual(preset.gainsDB.count, AudioLabSettings.bandCount)
            for g in preset.gainsDB {
                XCTAssertGreaterThanOrEqual(g, AudioLabSettings.minGainDB)
                XCTAssertLessThanOrEqual(g, AudioLabSettings.maxGainDB)
            }
        }
    }

    func testBiquadBoostsTargetFrequencyAndCutsTargetFrequency() {
        let sampleRate = 48000.0
        let frameCount = 4096
        let freq = 60.0

        var input = [Float](repeating: 0, count: frameCount)
        for i in 0..<frameCount {
            input[i] = Float(0.3 * sin(2.0 * Double.pi * freq * Double(i) / sampleRate))
        }

        let inputRMS = rms(Array(input.suffix(2048)))

        // +4 dB boost at 60 Hz
        var boostL = input
        var boostR = input
        var boostSettings = AudioLabSettings()
        boostSettings.bandGainsDB = [4.0, 0, 0, 0, 0]
        let boostState = AudioLabStreamState()
        boostState.configure(sampleRate: sampleRate)
        boostL.withUnsafeMutableBufferPointer { lBuf in
            boostR.withUnsafeMutableBufferPointer { rBuf in
                boostState.processStereo(left: lBuf.baseAddress!, right: rBuf.baseAddress!, frameCount: frameCount, settings: boostSettings, version: 2)
            }
        }
        let boostedRMS = rms(Array(boostL.suffix(2048)))
        XCTAssertGreaterThan(boostedRMS, inputRMS * 1.35)

        // -4 dB cut at 60 Hz
        var cutL = input
        var cutR = input
        var cutSettings = AudioLabSettings()
        cutSettings.bandGainsDB = [-4.0, 0, 0, 0, 0]
        let cutState = AudioLabStreamState()
        cutState.configure(sampleRate: sampleRate)
        cutL.withUnsafeMutableBufferPointer { lBuf in
            cutR.withUnsafeMutableBufferPointer { rBuf in
                cutState.processStereo(left: lBuf.baseAddress!, right: rBuf.baseAddress!, frameCount: frameCount, settings: cutSettings, version: 3)
            }
        }
        let cutRMS = rms(Array(cutL.suffix(2048)))
        XCTAssertLessThan(cutRMS, inputRMS * 0.78)
    }

    func testCrossmixBlendsChannels() {
        let frameCount = 64
        var left = [Float](repeating: 0.5, count: frameCount)
        var right = [Float](repeating: 0.0, count: frameCount)
        var settings = AudioLabSettings()
        settings.crossmix = true

        let state = AudioLabStreamState()
        state.configure(sampleRate: 44100)
        left.withUnsafeMutableBufferPointer { lBuf in
            right.withUnsafeMutableBufferPointer { rBuf in
                state.processStereo(left: lBuf.baseAddress!, right: rBuf.baseAddress!, frameCount: frameCount, settings: settings, version: 2)
            }
        }
        XCTAssertGreaterThan(right[32], 0.08)
        XCTAssertLessThan(left[32], 0.45)
    }

    func test8DAudioAnd3DRoomProduceFiniteNonZeroOutput() {
        let frameCount = 1024
        var left = (0..<frameCount).map { Float(0.25 * sin(2.0 * Double.pi * 440.0 * Double($0) / 44100.0)) }
        var right = left
        var settings = AudioLabSettings()
        settings.room3D = true
        settings.audio8D = true

        let state = AudioLabStreamState()
        state.configure(sampleRate: 44100)
        left.withUnsafeMutableBufferPointer { lBuf in
            right.withUnsafeMutableBufferPointer { rBuf in
                state.processStereo(left: lBuf.baseAddress!, right: rBuf.baseAddress!, frameCount: frameCount, settings: settings, version: 2)
            }
        }
        XCTAssertTrue(left.allSatisfy(\.isFinite))
        XCTAssertTrue(right.allSatisfy(\.isFinite))
        XCTAssertGreaterThan(rms(left), 0.05)
    }

    private func rms(_ samples: [Float]) -> Double {
        guard !samples.isEmpty else { return 0 }
        let sumSq = samples.reduce(0.0) { $0 + Double($1) * Double($1) }
        return sqrt(sumSq / Double(samples.count))
    }
}
