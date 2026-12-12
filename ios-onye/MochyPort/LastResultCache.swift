import Foundation

/// Cache một kết quả; chủ sở hữu phải xóa khi dữ liệu đầu vào ngoài key thay đổi.
final class LastResultCache<Key: Equatable, Value> {
    private var key: Key?
    private var value: Value?

    func get(_ key: Key) -> Value? {
        self.key == key ? value : nil
    }
    func store(_ value: Value, for key: Key) {
        self.key = key
        self.value = value
    }
    func clear() {
        key = nil
        value = nil
    }
}

struct LibraryFilterKey: Equatable {
    let query: String
    let favoritesOnly: Bool
    let downloadedOnly: Bool
    let sort: LibrarySort
    let localeIdentifier: String
    var listenFilter: LocalListenFilter = .all
}
