// Onye iOS is a port of Mochy Music by realidkroo: https://github.com/realidkroo/Mochy-Music
import Foundation
import AVFoundation
import MediaToolbox
import os

struct AudioLabBand: Identifiable, Equatable {
    let index: Int
    let frequencyHz: Double
    let label: String

    var id: Int { index }

    static let standard: [AudioLabBand] = [
        AudioLabBand(index: 0, frequencyHz: 60, label: "60Hz"),
        AudioLabBand(index: 1, frequencyHz: 150, label: "150Hz"),
        AudioLabBand(index: 2, frequencyHz: 400, label: "400Hz"),
        AudioLabBand(index: 3, frequencyHz: 1000, label: "1kHz"),
        AudioLabBand(index: 4, frequencyHz: 2400, label: "2.4kHz")
    ]
}

enum AudioLabPreset: String, CaseIterable, Identifiable, Codable {
    case custom = "custom"
    case flat = "flat"
    case club = "club"
    case acousticVocal = "acousticVocal"
    case lateNight = "lateNight"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .custom: return "Cài đặt của tôi"
        case .flat: return "Mặc định"
        case .club: return "Club Music"
        case .acousticVocal: return "Acoustic & Vocal"
        case .lateNight: return "Đêm khuya"
        }
    }

    var gainsDB: [Double] {
        switch self {
        case .custom: return [0, 0, 0, 0, 0]
        case .flat: return [0, 0, 0, 0, 0]
        case .club: return [3.2, 2.0, -0.6, 1.2, 2.4]
        case .acousticVocal: return [-0.8, 0.4, 2.2, 2.6, 1.4]
        case .lateNight: return [1.6, 0.8, -0.4, -1.0, -1.8]
        }
    }
}

struct AudioLabSettings: Codable, Equatable {
    static let minGainDB: Double = -4.0
    static let maxGainDB: Double = 4.0
    static let bandCount = 5

    var enabled: Bool = true
    var preset: AudioLabPreset = .flat
    var bandGainsDB: [Double] = [0, 0, 0, 0, 0]
    var room3D: Bool = false
    var audio8D: Bool = false
    var crossmix: Bool = false

    static func clampGain(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        return min(maxGainDB, max(minGainDB, value))
    }

    var normalizedGains: [Double] {
        var result = Array(bandGainsDB.prefix(Self.bandCount)).map(Self.clampGain)
        while result.count < Self.bandCount { result.append(0) }
        return result
    }

    var isBypassed: Bool {
        guard enabled else { return true }
        let hasEQ = normalizedGains.contains { abs($0) > 0.01 }
        return !hasEQ && !room3D && !audio8D && !crossmix
    }
}

/// Biquad peaking EQ filter (Robert Bristow-Johnson Audio EQ Cookbook).
struct BiquadFilter {
    var b0: Double = 1
    var b1: Double = 0
    var b2: Double = 0
    var a1: Double = 0
    var a2: Double = 0

    private var z1: Double = 0
    private var z2: Double = 0

    mutating func configurePeaking(sampleRate: Double, frequency: Double, q: Double, gainDB: Double) {
        guard sampleRate > 0, frequency > 0, frequency < sampleRate * 0.49, q > 0, gainDB.isFinite else {
            b0 = 1; b1 = 0; b2 = 0; a1 = 0; a2 = 0
            return
        }
        if abs(gainDB) < 0.005 {
            b0 = 1; b1 = 0; b2 = 0; a1 = 0; a2 = 0
            return
        }
        let a = pow(10.0, gainDB / 40.0)
        let w0 = 2.0 * Double.pi * frequency / sampleRate
        let cosW0 = cos(w0)
        let alpha = sin(w0) / (2.0 * q)

        let rawB0 = 1.0 + alpha * a
        let rawB1 = -2.0 * cosW0
        let rawB2 = 1.0 - alpha * a
        let rawA0 = 1.0 + alpha / a
        let rawA1 = -2.0 * cosW0
        let rawA2 = 1.0 - alpha / a

        b0 = rawB0 / rawA0
        b1 = rawB1 / rawA0
        b2 = rawB2 / rawA0
        a1 = rawA1 / rawA0
        a2 = rawA2 / rawA0
    }

    mutating func reset() {
        z1 = 0
        z2 = 0
    }

    @inline(__always)
    mutating func process(_ x: Double) -> Double {
        let y = b0 * x + z1
        z1 = b1 * x - a1 * y + z2
        z2 = b2 * x - a2 * y
        return y
    }
}

/// Real-time stereo DSP processor implementing 5-band EQ, 3D Room ambience, 8D auto-pan, and Crossmix.
final class AudioLabDSPProcessor {
    private let lock = UnsafeMutablePointer<os_unfair_lock>.allocate(capacity: 1)
    private var settings: AudioLabSettings
    private var version: UInt64 = 1

    init(settings: AudioLabSettings = AudioLabSettings()) {
        self.lock.initialize(to: os_unfair_lock())
        self.settings = settings
    }

    deinit {
        lock.deinitialize(count: 1)
        lock.deallocate()
    }

    func update(_ newSettings: AudioLabSettings) {
        os_unfair_lock_lock(lock)
        settings = newSettings
        version &+= 1
        os_unfair_lock_unlock(lock)
    }

    func snapshot() -> (AudioLabSettings, UInt64) {
        os_unfair_lock_lock(lock)
        let copy = settings
        let ver = version
        os_unfair_lock_unlock(lock)
        return (copy, ver)
    }

    func trySnapshot() -> (AudioLabSettings, UInt64)? {
        guard os_unfair_lock_trylock(lock) else { return nil }
        let copy = settings
        let ver = version
        os_unfair_lock_unlock(lock)
        return (copy, ver)
    }
}

/// Per-stream DSP state owned exclusively by the audio render thread (or unit tests).
final class AudioLabStreamState {
    private var sampleRate: Double = 44100
    private var leftFilters: [BiquadFilter] = Array(repeating: BiquadFilter(), count: AudioLabSettings.bandCount)
    private var rightFilters: [BiquadFilter] = Array(repeating: BiquadFilter(), count: AudioLabSettings.bandCount)
    private var lastVersion: UInt64 = 0
    private var cachedSettings = AudioLabSettings()

    // 3D Room short stereo early-reflection delay line
    private var delayLeft: [Float] = []
    private var delayRight: [Float] = []
    private var delayWriteIndex: Int = 0
    private var delayTapL: Int = 529
    private var delayTapR: Int = 838

    // 8D Audio LFO phase (radians)
    private var panPhase: Double = 0

    func configure(sampleRate: Double) {
        let rate = sampleRate > 8000 ? sampleRate : 44100
        self.sampleRate = rate
        let maxDelay = max(2048, Int(rate * 0.045))
        delayLeft = Array(repeating: 0, count: maxDelay)
        delayRight = Array(repeating: 0, count: maxDelay)
        delayWriteIndex = 0
        delayTapL = max(1, min(maxDelay - 1, Int(rate * 0.013)))
        delayTapR = max(1, min(maxDelay - 1, Int(rate * 0.021)))
        for i in 0..<leftFilters.count {
            leftFilters[i].reset()
            rightFilters[i].reset()
        }
        lastVersion = 0
    }

    func applySettingsIfNeeded(_ settings: AudioLabSettings, version: UInt64) {
        guard version != lastVersion else { return }
        cachedSettings = settings
        lastVersion = version
        let gains = settings.normalizedGains
        let q = 1.15
        for (idx, band) in AudioLabBand.standard.enumerated() {
            leftFilters[idx].configurePeaking(sampleRate: sampleRate, frequency: band.frequencyHz, q: q, gainDB: gains[idx])
            rightFilters[idx].configurePeaking(sampleRate: sampleRate, frequency: band.frequencyHz, q: q, gainDB: gains[idx])
        }
    }

    func processStereo(left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>, frameCount: Int, settings: AudioLabSettings, version: UInt64) {
        applySettingsIfNeeded(settings, version: version)
        guard !cachedSettings.isBypassed, frameCount > 0 else { return }

        let useEQ = cachedSettings.normalizedGains.contains { abs($0) > 0.01 }
        let use3D = cachedSettings.room3D && !delayLeft.isEmpty
        let use8D = cachedSettings.audio8D
        let useCrossmix = cachedSettings.crossmix
        let lfoStep = (2.0 * Double.pi * 0.14) / sampleRate // ~7.1s full 8D rotation
        let delayCount = delayLeft.count

        for i in 0..<frameCount {
            var l = Double(left[i])
            var r = Double(right[i])

            if useEQ {
                for b in 0..<AudioLabSettings.bandCount {
                    l = leftFilters[b].process(l)
                    r = rightFilters[b].process(r)
                }
            }

            if useCrossmix {
                // Natural Bauer-style stereo crossfeed + gentle mid cohesion
                let crossL = l * 0.78 + r * 0.22
                let crossR = r * 0.78 + l * 0.22
                l = crossL
                r = crossR
            }

            if use3D {
                let readIdxL = (delayWriteIndex - delayTapL + delayCount) % delayCount
                let readIdxR = (delayWriteIndex - delayTapR + delayCount) % delayCount
                let reflL = Double(delayLeft[readIdxL])
                let reflR = Double(delayRight[readIdxR])
                delayLeft[delayWriteIndex] = Float(l + reflR * 0.28)
                delayRight[delayWriteIndex] = Float(r + reflL * 0.28)
                delayWriteIndex = (delayWriteIndex + 1) % delayCount

                let mid = (l + r) * 0.5
                let side = (l - r) * 0.5 * 1.18
                l = (mid + side) + reflL * 0.20 + reflR * 0.10
                r = (mid - side) + reflR * 0.20 + reflL * 0.10
            }

            if use8D {
                let pan = sin(panPhase) // -1 (left) to +1 (right)
                panPhase += lfoStep
                if panPhase > 2.0 * Double.pi { panPhase -= 2.0 * Double.pi }
                let angle = (pan + 1.0) * 0.25 * Double.pi
                let gainL = cos(angle) * 1.15
                let gainR = sin(angle) * 1.15
                let monoBlend = (l + r) * 0.18
                l = l * gainL + monoBlend * (1.0 - gainR * 0.4)
                r = r * gainR + monoBlend * (1.0 - gainL * 0.4)
            }

            // Soft limiter to prevent digital clipping when boosting EQ/effects
            left[i] = Float(softLimit(l))
            right[i] = Float(softLimit(r))
        }
    }

    func processMono(samples: UnsafeMutablePointer<Float>, frameCount: Int, settings: AudioLabSettings, version: UInt64) {
        applySettingsIfNeeded(settings, version: version)
        guard !cachedSettings.isBypassed, frameCount > 0 else { return }
        let useEQ = cachedSettings.normalizedGains.contains { abs($0) > 0.01 }
        guard useEQ else { return }
        for i in 0..<frameCount {
            var s = Double(samples[i])
            for b in 0..<AudioLabSettings.bandCount {
                s = leftFilters[b].process(s)
            }
            samples[i] = Float(softLimit(s))
        }
    }

    @inline(__always)
    private func softLimit(_ x: Double) -> Double {
        if abs(x) <= 0.92 { return x }
        return tanh(x)
    }
}

private final class AudioLabTapContext {
    let processor: AudioLabDSPProcessor
    let state = AudioLabStreamState()
    var isFloat = false
    var isNonInterleaved = true
    var channelCount: UInt32 = 2
    var latestSettings = AudioLabSettings()
    var latestVersion: UInt64 = 0

    init(processor: AudioLabDSPProcessor) {
        self.processor = processor
    }
}

enum AudioLabTapBuilder {
    static func makeAudioMix(for asset: AVAsset, processor: AudioLabDSPProcessor) async -> AVAudioMix? {
        guard let audioTrack = try? await asset.loadTracks(withMediaType: .audio).first else { return nil }
        let context = AudioLabTapContext(processor: processor)
        let retained = Unmanaged.passRetained(context).toOpaque()

        var callbacks = MTAudioProcessingTapCallbacks(
            version: kMTAudioProcessingTapCallbacksVersion_0,
            clientInfo: retained,
            init: { _, clientInfo, tapStorageOut in
                tapStorageOut.pointee = clientInfo
            },
            finalize: { tap in
                let storage = MTAudioProcessingTapGetStorage(tap)
                Unmanaged<AudioLabTapContext>.fromOpaque(storage).release()
            },
            prepare: { tap, _, processingFormat in
                let storage = MTAudioProcessingTapGetStorage(tap)
                let ctx = Unmanaged<AudioLabTapContext>.fromOpaque(storage).takeUnretainedValue()
                let fmt = processingFormat.pointee
                ctx.isFloat = (fmt.mFormatFlags & kAudioFormatFlagIsFloat) != 0
                ctx.isNonInterleaved = (fmt.mFormatFlags & kAudioFormatFlagIsNonInterleaved) != 0
                ctx.channelCount = fmt.mChannelsPerFrame
                ctx.state.configure(sampleRate: fmt.mSampleRate)
            },
            unprepare: { _ in },
            process: { tap, numberFrames, _, bufferListInOut, numberFramesOut, flagsOut in
                var timeRange = CMTimeRange()
                let status = MTAudioProcessingTapGetSourceAudio(
                    tap,
                    numberFrames,
                    bufferListInOut,
                    flagsOut,
                    &timeRange,
                    numberFramesOut
                )
                guard status == noErr else { return }
                let storage = MTAudioProcessingTapGetStorage(tap)
                let ctx = Unmanaged<AudioLabTapContext>.fromOpaque(storage).takeUnretainedValue()
                guard ctx.isFloat else { return }
                if let (snap, ver) = ctx.processor.trySnapshot() {
                    ctx.latestSettings = snap
                    ctx.latestVersion = ver
                }
                let frames = Int(numberFramesOut.pointee)
                guard frames > 0 else { return }
                let abl = UnsafeMutableAudioBufferListPointer(bufferListInOut)

                if ctx.isNonInterleaved {
                    if abl.count >= 2,
                       let lPtr = abl[0].mData?.assumingMemoryBound(to: Float.self),
                       let rPtr = abl[1].mData?.assumingMemoryBound(to: Float.self) {
                        ctx.state.processStereo(left: lPtr, right: rPtr, frameCount: frames,
                                                settings: ctx.latestSettings, version: ctx.latestVersion)
                    } else if abl.count == 1,
                              let mPtr = abl[0].mData?.assumingMemoryBound(to: Float.self) {
                        ctx.state.processMono(samples: mPtr, frameCount: frames,
                                              settings: ctx.latestSettings, version: ctx.latestVersion)
                    }
                } else if abl.count == 1,
                          ctx.channelCount == 2,
                          let interleaved = abl[0].mData?.assumingMemoryBound(to: Float.self) {
                    var leftBuf = [Float](repeating: 0, count: frames)
                    var rightBuf = [Float](repeating: 0, count: frames)
                    for i in 0..<frames {
                        leftBuf[i] = interleaved[i * 2]
                        rightBuf[i] = interleaved[i * 2 + 1]
                    }
                    leftBuf.withUnsafeMutableBufferPointer { lBuf in
                        rightBuf.withUnsafeMutableBufferPointer { rBuf in
                            if let lBase = lBuf.baseAddress, let rBase = rBuf.baseAddress {
                                ctx.state.processStereo(left: lBase, right: rBase, frameCount: frames,
                                                        settings: ctx.latestSettings, version: ctx.latestVersion)
                            }
                        }
                    }
                    for i in 0..<frames {
                        interleaved[i * 2] = leftBuf[i]
                        interleaved[i * 2 + 1] = rightBuf[i]
                    }
                }
            }
        )

        var tap: Unmanaged<MTAudioProcessingTap>?
        let status = MTAudioProcessingTapCreate(
            kCFAllocatorDefault,
            &callbacks,
            kMTAudioProcessingTapCreationFlag_PostEffects,
            &tap
        )
        guard status == noErr, let createdTap = tap else {
            Unmanaged<AudioLabTapContext>.fromOpaque(retained).release()
            return nil
        }

        let params = AVMutableAudioMixInputParameters(track: audioTrack)
        params.audioTapProcessor = createdTap.takeRetainedValue()
        let mix = AVMutableAudioMix()
        mix.inputParameters = [params]
        return mix
    }
}

@MainActor
final class AudioLabController: ObservableObject {
    private static let storageKey = "onye.audiolab.settings.v1"

    @Published private(set) var settings: AudioLabSettings {
        didSet {
            processor.update(settings)
            save()
        }
    }

    let processor: AudioLabDSPProcessor
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let loaded: AudioLabSettings
        if let data = defaults.data(forKey: Self.storageKey),
           let decoded = try? JSONDecoder().decode(AudioLabSettings.self, from: data) {
            loaded = decoded
        } else {
            loaded = AudioLabSettings()
        }
        self.settings = loaded
        self.processor = AudioLabDSPProcessor(settings: loaded)
    }

    func setEnabled(_ enabled: Bool) {
        settings.enabled = enabled
    }

    func setBandGain(index: Int, gainDB: Double) {
        guard (0..<AudioLabSettings.bandCount).contains(index) else { return }
        var gains = settings.normalizedGains
        gains[index] = AudioLabSettings.clampGain(gainDB)
        settings.bandGainsDB = gains
        settings.preset = .custom
    }

    func selectPreset(_ preset: AudioLabPreset) {
        settings.preset = preset
        if preset != .custom {
            settings.bandGainsDB = preset.gainsDB
        }
    }

    func toggleRoom3D() { settings.room3D.toggle() }
    func toggleAudio8D() { settings.audio8D.toggle() }
    func toggleCrossmix() { settings.crossmix.toggle() }

    func setCrossmix(_ enabled: Bool) {
        settings.crossmix = enabled
    }

    func reset() {
        settings = AudioLabSettings()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(settings) {
            defaults.set(data, forKey: Self.storageKey)
        }
    }
}
