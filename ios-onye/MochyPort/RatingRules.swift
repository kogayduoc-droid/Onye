import Foundation

enum RatingRules {
    static func validRequest(_ value: Int) -> Bool { (0...5).contains(value) }
    static func displayed(_ value: Int?) -> Int? {
        guard let value = value, (1...5).contains(value) else { return nil }
        return value
    }
}
