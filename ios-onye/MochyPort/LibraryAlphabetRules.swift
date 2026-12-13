import Foundation

/// Một phần chỉ mục Android: chữ đầu, kana/Hangul và phiên âm Hán tự ước lượng.
/// Không khẳng định tương đương ICU Android hoặc phân biệt chính xác ngôn ngữ.
enum LibraryAlphabetRules {
    static let symbols = "#"
    private static let hanInitials: NSCache<NSString, NSString> = {
        let cache = NSCache<NSString, NSString>()
        cache.countLimit = 2_048
        return cache
    }()

    private static func isHan(_ value: UInt32) -> Bool {
        (0x3400...0x4DBF).contains(value) || (0x4E00...0x9FFF).contains(value) ||
        (0xF900...0xFAFF).contains(value) || (0x20000...0x2FA1F).contains(value) ||
        (0x30000...0x323AF).contains(value)
    }

    private static func isKana(_ value: UInt32) -> Bool {
        (0x3040...0x30FF).contains(value) || (0x31F0...0x31FF).contains(value) ||
        (0xFF66...0xFF9D).contains(value)
    }

    /// Phiên âm theo Foundation, có thể khác Android và không xác định được mọi chữ.
    private static func hanInitial(_ scalar: Unicode.Scalar) -> String {
        let key = String(scalar) as NSString
        if let cached = hanInitials.object(forKey: key) { return cached as String }
        let latin = (key as String).applyingTransform(.toLatin, reverse: false) ?? ""
        let folded = latin.folding(options: [.diacriticInsensitive, .widthInsensitive],
                                   locale: Locale(identifier: "en_US_POSIX")).uppercased()
        let first = folded.unicodeScalars.first?.value ?? 0
        let result = (65...90).contains(first) ? String(Unicode.Scalar(first)!) : "#"
        hanInitials.setObject(result as NSString, forKey: key)
        return result
    }

    static func section(title: String) -> String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let foldedWidth = trimmed.precomposedStringWithCompatibilityMapping
        guard let scalar = foldedWidth.unicodeScalars.first else { return symbols }
        if isHan(scalar.value) {
            // Như Android, tên bắt đầu bằng Hán tự và có kana được xếp riêng.
            if foldedWidth.unicodeScalars.contains(where: { isKana($0.value) }) { return "漢 · Nhật" }
            return "漢 · " + hanInitial(scalar)
        }
        var code = scalar.value
        if (0x30A1...0x30F6).contains(code) { code -= 0x60 } // Katakana -> hiragana.
        let kana: [(ClosedRange<UInt32>, String)] = [
            (0x3041...0x304A, "あ"), (0x304B...0x3054, "か"), (0x3055...0x305E, "さ"),
            (0x305F...0x3069, "た"), (0x306A...0x306E, "な"), (0x306F...0x307D, "は"),
            (0x307E...0x3082, "ま"), (0x3083...0x3088, "や"), (0x3089...0x308D, "ら"),
            (0x308E...0x3093, "わ"), (0x3095...0x3096, "か")
        ]
        if let row = kana.first(where: { $0.0.contains(code) }) { return row.1 }
        // Theo Android, các kana khác rơi vào hàng あ.
        if (0x3040...0x30FF).contains(scalar.value) { return "あ" }
        let hangulRows = ["가", "나", "다", "라", "마", "바", "사", "아", "자", "차", "카", "타", "파", "하"]
        let initialToRow = [0, 0, 1, 2, 2, 3, 4, 5, 5, 6, 6, 7, 8, 8, 9, 10, 11, 12, 13]
        let initial: Int?
        if (0xAC00...0xD7A3).contains(code) { initial = Int((code - 0xAC00) / 588) }
        else if (0x1100...0x1112).contains(code) { initial = Int(code - 0x1100) }
        else { initial = nil }
        if let initial = initial { return hangulRows[initialToRow[initial]] }
        let normalized = LibrarySearch.normalized(trimmed)
        guard let first = normalized.first, first.isLetter else { return symbols }
        return String(first).uppercased(with: Locale(identifier: "vi_VN"))
    }

    /// Thứ tự hệ chữ theo ý tưởng Android; trong từng hệ chữ khác vẫn dùng locale hệ thống.
    private static func scriptOrder(_ label: String) -> Int {
        if label == symbols { return 1 }
        if label == "漢 · Nhật" { return 2 }
        if label.hasPrefix("漢 · ") { return 4 }
        guard let scalar = label.unicodeScalars.first else { return 12 }
        let value = scalar.value
        if (65...90).contains(value) { return 0 }
        if isKana(value) { return 2 }
        if (0xAC00...0xD7A3).contains(value) || (0x1100...0x11FF).contains(value) { return 3 }
        if (0x0400...0x052F).contains(value) { return 5 }
        if (0x0370...0x03FF).contains(value) { return 6 }
        if (0x0600...0x06FF).contains(value) { return 7 }
        if (0x0590...0x05FF).contains(value) { return 8 }
        if (0x0E00...0x0E7F).contains(value) { return 9 }
        if (0x0900...0x0DFF).contains(value) { return 10 }
        return 11
    }

    static func less(_ lhs: String, _ rhs: String) -> Bool {
        if lhs == rhs { return false }
        let leftOrder = scriptOrder(lhs), rightOrder = scriptOrder(rhs)
        if leftOrder != rightOrder { return leftOrder < rightOrder }
        if leftOrder == 2 {
            let rows = ["あ", "か", "さ", "た", "な", "は", "ま", "や", "ら", "わ", "漢 · Nhật"]
            let l = rows.firstIndex(of: lhs) ?? rows.count
            let r = rows.firstIndex(of: rhs) ?? rows.count
            if l != r { return l < r }
        }
        if leftOrder == 3 {
            let rows = ["가", "나", "다", "라", "마", "바", "사", "아", "자", "차", "카", "타", "파", "하"]
            let l = rows.firstIndex(of: lhs) ?? rows.count
            let r = rows.firstIndex(of: rhs) ?? rows.count
            if l != r { return l < r }
        }
        let comparison = lhs.localizedStandardCompare(rhs)
        return comparison == .orderedSame ? lhs < rhs : comparison == .orderedAscending
    }
}
