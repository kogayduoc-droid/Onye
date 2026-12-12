import Foundation
import Network

struct NetworkSnapshot: Equatable, Sendable {
    enum Connection: Equatable, Sendable { case checking, offline, wifi, cellular, other }
    let connection: Connection
    let isExpensive: Bool

    static let checking = NetworkSnapshot(connection: .checking, isExpensive: false)
    var permitsWifiOnlyDownload: Bool { connection == .wifi && !isExpensive }
    var label: String {
        switch connection {
        case .checking: return "Đang kiểm tra kết nối"
        case .offline: return "Thiết bị chưa có kết nối mạng"
        case .wifi: return isExpensive ? "Wi-Fi có thể tốn dữ liệu" : "Đang dùng Wi-Fi"
        case .cellular: return "Đang dùng dữ liệu di động"
        case .other: return isExpensive ? "Kết nối có thể tốn dữ liệu" : "Đang có kết nối mạng"
        }
    }
}

/// Theo dõi kết nối cục bộ, không gửi dữ liệu ra mạng.
final class OnyeNetworkMonitor {
    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "org.onye.network-monitor")

    init(onChange: @escaping (NetworkSnapshot) -> Void) {
        monitor.pathUpdateHandler = { path in
            let connection: NetworkSnapshot.Connection
            if path.status != .satisfied { connection = .offline }
            else if path.usesInterfaceType(.wifi) { connection = .wifi }
            else if path.usesInterfaceType(.cellular) { connection = .cellular }
            else { connection = .other }
            onChange(NetworkSnapshot(connection: connection, isExpensive: path.isExpensive))
        }
        monitor.start(queue: queue)
    }
    deinit { monitor.cancel() }
}
