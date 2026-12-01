import Foundation
import LeashCore
import Network
import Synchronization
import SystemConfiguration

struct NetworkState: Equatable, Sendable {
    var network: NetworkID?
    var interfaceIndex: UInt32?
    var isExpensive: Bool

    static let none = NetworkState(network: nil, interfaceIndex: nil, isExpensive: false)
}

/// Follows the default route and names the network by its interface type and the gateway's MAC address.
final class NetworkWatcher: Sendable {
    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "me.sectiontn.leash.network")
    private let onChange: @Sendable (NetworkState) -> Void
    private let stopped = Atomic<Bool>(false)
    /// Counts path updates. A retry for an older path stops.
    private let generation = Atomic<Int>(0)

    init(onChange: @escaping @Sendable (NetworkState) -> Void) {
        self.onChange = onChange
    }

    func start() {
        monitor.pathUpdateHandler = { [weak self] path in
            guard let self else { return }
            update(path, attempt: 0, generation: generation.add(1, ordering: .relaxed).newValue)
        }
        monitor.start(queue: queue)
    }

    /// Updates and retries run on the queue, so after this returns the last state reported is none.
    func stop() {
        queue.sync {
            stopped.store(true, ordering: .relaxed)
            monitor.cancel()
        }
        onChange(.none)
    }

    /// A gateway missing from the ARP table is looked up every 2 s for 30 s, then every 30 s, until the path changes.
    private func update(_ path: NWPath, attempt: Int, generation current: Int) {
        guard !stopped.load(ordering: .relaxed), generation.load(ordering: .relaxed) == current else { return }
        let state = Self.state(for: path)
        onChange(state)
        guard state.network == nil, state.interfaceIndex != nil else { return }
        queue.asyncAfter(deadline: .now() + (attempt < 15 ? 2 : 30)) { [weak self] in
            guard let self else { return }
            update(monitor.currentPath, attempt: attempt + 1, generation: current)
        }
    }

    /// The IPv4 router names the network. An IPv6-only network (464XLAT) has none with a MAC, so its IPv6 router does.
    private static func state(for path: NWPath) -> NetworkState {
        let unknown = NetworkState(network: nil, interfaceIndex: nil, isExpensive: path.isExpensive)
        guard path.status == .satisfied, let store = SCDynamicStoreCreate(nil, "Leash" as CFString, nil, nil) else {
            return unknown
        }
        let globals = ["State:/Network/Global/IPv4", "State:/Network/Global/IPv6"].compactMap {
            SCDynamicStoreCopyValue(store, $0 as CFString) as? [String: Any]
        }
        let routed = globals.filter { $0["Router"] is String && $0["PrimaryInterface"] is String }
        guard let name = routed.first?["PrimaryInterface"] as? String else { return unknown }
        let index = if_nametoindex(name)
        let type = path.availableInterfaces.first { $0.name == name }.map { interfaceType($0.type) } ?? .other
        let mac = routed.lazy.filter { $0["PrimaryInterface"] as? String == name }
            .compactMap { ($0["Router"] as? String).flatMap { gatewayMAC(router: $0, index: index) } }.first
        let network = mac.flatMap { NetworkID(interfaceType: type, gatewayMACBytes: $0) }
        return NetworkState(network: network, interfaceIndex: index == 0 ? nil : index, isExpensive: path.isExpensive)
    }

    private static func interfaceType(_ type: NWInterface.InterfaceType) -> InterfaceType {
        switch type {
        case .wifi: .wifi
        case .wiredEthernet: .wired
        case .cellular: .cellular
        default: .other
        }
    }

    /// IPv4 routers from the kernel's ARP table, IPv6 routers from their EUI-64 link-local address.
    private static func gatewayMAC(router: String, index: UInt32) -> [UInt8]? {
        let text = router.split(separator: "%").first.map(String.init) ?? router
        var ipv6 = [UInt8](repeating: 0, count: 16)
        if inet_pton(AF_INET6, text, &ipv6) == 1 { return macAddress(fromEUI64: ipv6) }
        var routerAddress = in_addr()
        guard inet_pton(AF_INET, text, &routerAddress) == 1 else { return nil }
        var mib: [Int32] = [CTL_NET, PF_ROUTE, 0, AF_INET, NET_RT_FLAGS, RTF_LLINFO]
        var length = 0
        guard sysctl(&mib, UInt32(mib.count), nil, &length, nil, 0) == 0 else { return nil }
        var buffer = [UInt8](repeating: 0, count: length)
        guard sysctl(&mib, UInt32(mib.count), &buffer, &length, nil, 0) == 0 else { return nil }
        return buffer.withUnsafeBytes { raw -> [UInt8]? in
            var offset = 0
            while offset + MemoryLayout<rt_msghdr>.size <= length {
                let header = raw.loadUnaligned(fromByteOffset: offset, as: rt_msghdr.self)
                let messageLength = Int(header.rtm_msglen)
                guard messageLength > 0 else { return nil }
                let addressOffset = offset + MemoryLayout<rt_msghdr>.size
                let address = raw.loadUnaligned(fromByteOffset: addressOffset, as: sockaddr_in.self)
                let linkOffset = addressOffset + roundUp(Int(address.sin_len))
                if address.sin_addr.s_addr == routerAddress.s_addr,
                    linkOffset + MemoryLayout<sockaddr_dl>.size <= offset + messageLength
                {
                    let link = raw.loadUnaligned(fromByteOffset: linkOffset, as: sockaddr_dl.self)
                    let dataOffset = linkOffset + MemoryLayout.offset(of: \sockaddr_dl.sdl_data)! + Int(link.sdl_nlen)
                    if link.sdl_alen == 6, UInt32(link.sdl_index) == index, dataOffset + 6 <= offset + messageLength {
                        return (0..<6).map { raw[dataOffset + $0] }
                    }
                }
                offset += messageLength
            }
            return nil
        }
    }

    private static func roundUp(_ length: Int) -> Int {
        length > 0 ? 1 + ((length - 1) | (MemoryLayout<UInt32>.size - 1)) : MemoryLayout<UInt32>.size
    }
}
