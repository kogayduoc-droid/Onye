// Onye iOS is a port of Mochy Music by realidkroo: https://github.com/realidkroo/Mochy-Music
import SwiftUI
import UIKit

enum OnyeAppearanceMode: String, CaseIterable, Identifiable {
    case system = "system"
    case dark = "dark"
    case light = "light"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .system: return "Theo hệ thống"
        case .dark: return "Tối (Mochy)"
        case .light: return "Sáng"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .dark: return .dark
        case .light: return .light
        }
    }
}

enum OnyeTabBarStyle: String, CaseIterable, Identifiable {
    case detachedSearch = "detachedSearch"
    case unified = "unified"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .detachedSearch: return "3 tab + nút Tìm kiếm tròn (Mặc định)"
        case .unified: return "4 tab gộp một thanh kính"
        }
    }
}

enum OnyeTab: String, CaseIterable, Identifiable {
    case home
    case library
    case profile
    case search

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: return "Trang chủ"
        case .library: return "Thư viện"
        case .profile: return "Hồ sơ"
        case .search: return "Tìm kiếm"
        }
    }

    var icon: String {
        switch self {
        case .home: return "house.fill"
        case .library: return "music.note.list"
        case .profile: return "person.crop.circle.fill"
        case .search: return "magnifyingglass"
        }
    }
}

enum OnyeNowPlayingStyle: String, CaseIterable, Identifiable {
    case arcVinyl = "arc"
    case glowLyrics = "glow"
    case cinematic = "cinematic"
    case audioLab = "equalizer"

    var id: String { rawValue }

    var shortTitle: String {
        switch self {
        case .arcVinyl: return "Đĩa cong"
        case .glowLyrics: return "Lời Glow"
        case .cinematic: return "Tràn viền"
        case .audioLab: return "Equalizer"
        }
    }
}

enum OnyeDesign {
    static let darkCanvas = Color(red: 7.0 / 255.0, green: 7.0 / 255.0, blue: 12.0 / 255.0) // #07070C
    static let lightCanvas = Color(red: 245.0 / 255.0, green: 245.0 / 255.0, blue: 249.0 / 255.0)
    static let mochyAccent = Color(red: 0.78, green: 0.34, blue: 0.96)
    static let mochyPink = Color(red: 0.96, green: 0.38, blue: 0.68)
    static let spring = Animation.spring(response: 0.38, dampingFraction: 0.78)

    static func canvas(for scheme: ColorScheme) -> Color {
        scheme == .dark ? darkCanvas : lightCanvas
    }

    static func ambientGradient(accent: Color, scheme: ColorScheme) -> LinearGradient {
        if scheme == .dark {
            return LinearGradient(
                colors: [accent.opacity(0.42), accent.opacity(0.16), darkCanvas],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        } else {
            return LinearGradient(
                colors: [accent.opacity(0.22), accent.opacity(0.08), lightCanvas],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }
}

struct LiquidGlassSurface<S: InsettableShape>: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    let shape: S
    var tint: Color = .clear
    var elevation: CGFloat = 12

    func body(content: Content) -> some View {
        content
            .background {
                ZStack {
                    shape.fill(.ultraThinMaterial)
                    if tint != .clear {
                        shape.fill(tint.opacity(scheme == .dark ? 0.14 : 0.08))
                    }
                    shape.fill(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(scheme == .dark ? 0.16 : 0.55),
                                Color.white.opacity(scheme == .dark ? 0.03 : 0.12),
                                Color.clear
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                }
            }
            .overlay {
                shape.strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(scheme == .dark ? 0.34 : 0.75),
                            Color.white.opacity(scheme == .dark ? 0.10 : 0.25),
                            Color.white.opacity(scheme == .dark ? 0.05 : 0.15)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.9
                )
            }
            .shadow(color: Color.black.opacity(scheme == .dark ? 0.36 : 0.12), radius: elevation, x: 0, y: 6)
    }
}

extension View {
    func liquidGlass<S: InsettableShape>(in shape: S, tint: Color = .clear, elevation: CGFloat = 12) -> some View {
        modifier(LiquidGlassSurface(shape: shape, tint: tint, elevation: elevation))
    }
}

struct ArtworkRGB: Equatable {
    let red: Double
    let green: Double
    let blue: Double

    static let fallback = ArtworkRGB(red: 0.76, green: 0.32, blue: 0.72)

    var color: Color {
        Color(red: red, green: green, blue: blue)
    }
}

enum ArtworkColorExtractor {
    private static let lock = NSLock()
    private static var cache: [ObjectIdentifier: ArtworkRGB] = [:]

    static func averageRGB(from image: UIImage?) -> ArtworkRGB {
        guard let image = image, let cgImage = image.cgImage else { return .fallback }
        let key = ObjectIdentifier(image)
        lock.lock()
        if let cached = cache[key] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        let result = computeRGB(cgImage: cgImage)
        lock.lock()
        if cache.count > 128 { cache.removeAll() }
        cache[key] = result
        lock.unlock()
        return result
    }

    static func computeRGB(cgImage: CGImage) -> ArtworkRGB {
        let size = 8
        var pixels = [UInt8](repeating: 0, count: size * size * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: &pixels,
            width: size,
            height: size,
            bitsPerComponent: 8,
            bytesPerRow: size * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return .fallback
        }
        context.interpolationQuality = .low
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: size, height: size))

        var rSum = 0.0
        var gSum = 0.0
        var bSum = 0.0
        var weightSum = 0.0
        for i in stride(from: 0, to: pixels.count, by: 4) {
            let r = Double(pixels[i]) / 255.0
            let g = Double(pixels[i + 1]) / 255.0
            let b = Double(pixels[i + 2]) / 255.0
            let a = Double(pixels[i + 3]) / 255.0
            guard a > 0.1 else { continue }
            let maxC = max(r, g, b)
            let minC = min(r, g, b)
            let sat = maxC > 0 ? (maxC - minC) / maxC : 0
            // Ưu tiên màu có độ bão hòa để ánh sáng ambient không bị xám xịt.
            let weight = 0.25 + sat * 1.5
            rSum += r * weight
            gSum += g * weight
            bSum += b * weight
            weightSum += weight
        }
        guard weightSum > 0 else { return .fallback }
        let r = min(1, max(0.08, rSum / weightSum))
        let g = min(1, max(0.08, gSum / weightSum))
        let b = min(1, max(0.08, bSum / weightSum))
        return ArtworkRGB(red: r, green: g, blue: b)
    }

    static func clearCache() {
        lock.lock()
        cache.removeAll()
        lock.unlock()
    }
}

enum AudioFormatBadge {
    static func label(for track: Track?, metadata: TrackMetadata?) -> String? {
        if let mime = metadata?.serverTechnical?.contentType?.trimmingCharacters(in: .whitespacesAndNewlines),
           let fromMime = fromContentType(mime) {
            return fromMime
        }
        if let original = track?.originalExtension?.trimmingCharacters(in: .whitespacesAndNewlines), !original.isEmpty {
            return normalized(original)
        }
        if let ext = track?.url.pathExtension.trimmingCharacters(in: .whitespacesAndNewlines), !ext.isEmpty {
            return normalized(ext)
        }
        return nil
    }

    static func fromContentType(_ mime: String) -> String? {
        let lower = mime.lowercased()
        if lower.contains("flac") { return "FLAC" }
        if lower.contains("alac") { return "ALAC" }
        if lower.contains("opus") { return "OPUS" }
        if lower.contains("aac") || lower.contains("mp4") || lower.contains("m4a") { return "AAC" }
        if lower.contains("mpeg") || lower.contains("mp3") { return "MP3" }
        if lower.contains("ogg") || lower.contains("vorbis") { return "OGG" }
        if lower.contains("wav") { return "WAV" }
        if lower.contains("aiff") { return "AIFF" }
        return nil
    }

    static func normalized(_ raw: String) -> String? {
        let cleaned = raw.trimmingCharacters(in: CharacterSet(charactersIn: ". \t\n")).uppercased()
        guard !cleaned.isEmpty, cleaned.count <= 8 else { return nil }
        switch cleaned {
        case "FLAC": return "FLAC"
        case "ALAC": return "ALAC"
        case "WAV", "WAVE": return "WAV"
        case "AIFF", "AIF": return "AIFF"
        case "OPUS": return "OPUS"
        case "AAC", "M4A": return "AAC"
        case "MP3": return "MP3"
        case "OGG", "OGA": return "OGG"
        default: return cleaned
        }
    }
}

func onyeTimeText(_ value: Double) -> String {
    guard value.isFinite && value >= 0 else { return "0:00" }
    let seconds = Int(min(value, Double(Int32.max)))
    return String(format: "%d:%02d", seconds / 60, seconds % 60)
}
