import Foundation

enum ImportNamePolicy {
    /// Trả nil nếu phải bỏ qua; chỉ tạo tên tệp đơn lẻ, không tạo đường dẫn.
    static func choose(_ original: String, renameDuplicates: Bool, exists: (String) -> Bool) -> String? {
        guard !original.isEmpty, original != ".", original != "..", !original.hasPrefix(".import-"),
              !original.contains("/"), !original.contains("\\"),
              !original.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }),
              original.utf8.count <= 255 else { return nil }
        if !exists(original) { return original }
        guard renameDuplicates else { return nil }
        let url = URL(fileURLWithPath: original)
        let ext = url.pathExtension
        let extensionPart = ext.isEmpty ? "" : "." + ext
        let stem = ext.isEmpty ? original : url.deletingPathExtension().lastPathComponent
        guard !stem.isEmpty, extensionPart.utf8.count < 200 else { return nil }
        for index in 2...10_000 {
            let suffix = " (\(index))" + extensionPart
            let budget = 255 - suffix.utf8.count
            var base = ""
            for character in stem {
                let next = String(character)
                if base.utf8.count + next.utf8.count > budget { break }
                base += next
            }
            guard !base.isEmpty else { return nil }
            let candidate = base + suffix
            if !exists(candidate) { return candidate }
        }
        return nil
    }
}
