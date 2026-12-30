import Foundation
import Network
import Combine

/// Tracks whether downloads are allowed under the Wi-Fi-only setting.
/// Wi-Fi and wired ethernet count as unmetered; personal hotspots are metered (`isExpensive`).
final class NetworkMonitor: ObservableObject {
    @Published private(set) var isConnected = true
    @Published private(set) var isOnWiFi = true

    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "com.geniusmedia.network-monitor")

    init() {
        monitor.pathUpdateHandler = { [weak self] path in
            let connected = path.status == .satisfied
            let unmeteredWiFi = (path.usesInterfaceType(.wifi) || path.usesInterfaceType(.wiredEthernet)) && !path.isExpensive
            DispatchQueue.main.async {
                self?.isConnected = connected
                self?.isOnWiFi = connected && unmeteredWiFi
            }
        }
        monitor.start(queue: queue)
    }

    deinit {
        monitor.cancel()
    }

    func allowsDownloads(wifiOnly: Bool) -> Bool {
        if !wifiOnly { return true }
        return isConnected && isOnWiFi
    }
}
