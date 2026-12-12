import Foundation

enum DownloadQuota {
    static let choices = [0, 1, 2, 5, 10]
    static let gib: Int64 = 1_073_741_824
    static func valid(_ value: Int) -> Bool { choices.contains(value) }
    /// nil nghĩa là không tính được an toàn; 0 là đã hết quota.
    static func remaining(gibibytes: Int, sizes: [Int64?]) -> Int64? {
        guard valid(gibibytes), gibibytes > 0 else { return nil }
        var used: Int64 = 0
        for size in sizes {
            guard let size = size, size >= 0 else { return nil }
            let (next, overflow) = used.addingReportingOverflow(size)
            guard !overflow else { return nil }
            used = next
        }
        return max(0, Int64(gibibytes) * gib - used)
    }
}
