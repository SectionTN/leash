public enum InterfaceType: String, Codable, Sendable {
    case wifi, wired, cellular, other

    /// The name macOS shows, with a non-breaking hyphen in Wi‑Fi.
    public var displayName: String {
        switch self {
        case .wifi: "Wi\u{2011}Fi"
        case .wired: "Ethernet"
        case .cellular: "Cellular"
        case .other: "Network"
        }
    }

    /// "Wi‑Fi network", or "This network" when macOS gives no type.
    public var networkTitle: String {
        self == .other ? "This network" : "\(displayName) network"
    }
}

/// A network, known by the interface type and the MAC address of its default gateway.
public struct NetworkID: Hashable, Codable, Sendable {
    public let interfaceType: InterfaceType
    /// Lowercase, colon-separated, two digits per byte.
    public let gatewayMAC: String

    public init?(interfaceType: InterfaceType, gatewayMACBytes: [UInt8]) {
        guard gatewayMACBytes.count == 6, gatewayMACBytes.contains(where: { $0 != 0 }) else { return nil }
        self.interfaceType = interfaceType
        self.gatewayMAC = gatewayMACBytes.map { byte in
            let hex = String(byte, radix: 16)
            return byte < 0x10 ? "0" + hex : hex
        }.joined(separator: ":")
    }

    /// Goes through the byte init, so a decoded MAC is checked and written the same way.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let mac = try container.decode(String.self, forKey: .gatewayMAC)
        let parts = mac.split(separator: ":", omittingEmptySubsequences: false)
        let bytes = parts.compactMap { $0.count == 2 && $0.allSatisfy(\.isHexDigit) ? UInt8($0, radix: 16) : nil }
        let type = try container.decode(InterfaceType.self, forKey: .interfaceType)
        guard parts.count == bytes.count, let network = NetworkID(interfaceType: type, gatewayMACBytes: bytes) else {
            throw DecodingError.dataCorruptedError(forKey: .gatewayMAC, in: container, debugDescription: mac)
        }
        self = network
    }

    private enum CodingKeys: String, CodingKey {
        case interfaceType, gatewayMAC
    }
}

/// The MAC an IPv6 address's EUI-64 interface identifier was built from: ff:fe in the middle, the U/L bit flipped.
public func macAddress(fromEUI64 address: [UInt8]) -> [UInt8]? {
    guard address.count == 16, address[11] == 0xff, address[12] == 0xfe else { return nil }
    return [address[8] ^ 0x02, address[9], address[10], address[13], address[14], address[15]]
}
