public enum TrafficDirection: Sendable {
    case inbound, outbound
}

/// An IP address as two words. IPv4 sits in the low 32 bits of `low`.
public struct IPAddressBits: Hashable, Sendable {
    public var high: UInt64
    public var low: UInt64
    public var isIPv6: Bool

    public init(high: UInt64, low: UInt64, isIPv6: Bool) {
        self.high = high
        self.low = low
        self.isIPv6 = isIPv6
    }

    /// 4 or 16 bytes in network order. An IPv4-mapped IPv6 address becomes IPv4.
    public init?(bytes: some Collection<UInt8>) {
        let bytes = Array(bytes)
        switch bytes.count {
        case 4:
            self.init(high: 0, low: word(bytes, 0, count: 4), isIPv6: false)
        case 16:
            let isMapped = bytes[0..<10].allSatisfy { $0 == 0 } && bytes[10] == 0xff && bytes[11] == 0xff
            if isMapped {
                self.init(high: 0, low: word(bytes, 12, count: 4), isIPv6: false)
            } else {
                self.init(high: word(bytes, 0, count: 8), low: word(bytes, 8, count: 8), isIPv6: true)
            }
        default:
            return nil
        }
    }
}

/// One IP packet, seen from this Mac: `local` is the source of an outbound packet and the destination of an inbound one.
public struct PacketInfo: Equatable, Sendable {
    public let proto: UInt8
    public let local: IPAddressBits
    public let localPort: UInt16
    public let remote: IPAddressBits
    public let remotePort: UInt16
    /// The IP packet's total length, headers included.
    public let ipLength: Int
    public let direction: TrafficDirection
}

/// What packets of one connection share. UDP is keyed by local port alone, because an unconnected socket has no single remote.
public struct ConnectionKey: Hashable, Sendable {
    public let proto: UInt8
    public let localPort: UInt16
    public let remote: IPAddressBits
    public let remotePort: UInt16

    public static func tcp(localPort: UInt16, remote: IPAddressBits, remotePort: UInt16) -> ConnectionKey {
        ConnectionKey(proto: 6, localPort: localPort, remote: remote, remotePort: remotePort)
    }

    public static func udp(localPort: UInt16) -> ConnectionKey {
        ConnectionKey(
            proto: 17, localPort: localPort, remote: IPAddressBits(high: 0, low: 0, isIPv6: false), remotePort: 0)
    }

    /// Nil for protocols other than TCP and UDP, and for packets whose ports couldn't be read, such as fragments.
    public init?(_ packet: PacketInfo) {
        guard packet.localPort != 0 || packet.remotePort != 0 else { return nil }
        switch packet.proto {
        case 6: self = .tcp(localPort: packet.localPort, remote: packet.remote, remotePort: packet.remotePort)
        case 17: self = .udp(localPort: packet.localPort)
        default: return nil
        }
    }

    private init(proto: UInt8, localPort: UInt16, remote: IPAddressBits, remotePort: UInt16) {
        self.proto = proto
        self.localPort = localPort
        self.remote = remote
        self.remotePort = remotePort
    }
}

/// How a frame starts. The packet provider knows it from the interface type, so only unknown interfaces guess.
public enum LinkLayer: Sendable {
    case ethernet, detect
}

/// Reads a frame from the packet filter: an optional link header, then an IPv4 or IPv6 packet.
public func parsePacket(
    _ frame: UnsafeRawBufferPointer, direction: TrafficDirection, link: LinkLayer = .detect
) -> PacketInfo? {
    let start = linkHeaderLength(frame, link: link)
    let count = frame.count - start
    guard count >= 20 else { return nil }
    let version = frame[start] >> 4
    var header: Int
    var total: Int
    var proto: UInt8
    var fragment = false
    var source: IPAddressBits
    var destination: IPAddressBits
    if version == 4 {
        header = Int(frame[start] & 0x0f) * 4
        guard header >= 20, count >= header else { return nil }
        total = Int(be16(frame, start + 2))
        proto = frame[start + 9]
        fragment = be16(frame, start + 6) & 0x1fff != 0
        source = IPAddressBits(high: 0, low: rawWord(frame, start + 12, count: 4), isIPv6: false)
        destination = IPAddressBits(high: 0, low: rawWord(frame, start + 16, count: 4), isIPv6: false)
    } else if version == 6 {
        guard count >= 40 else { return nil }
        header = 40
        total = 40 + Int(be16(frame, start + 4))
        proto = frame[start + 6]
        source = IPAddressBits(
            high: rawWord(frame, start + 8, count: 8), low: rawWord(frame, start + 16, count: 8), isIPv6: true)
        destination = IPAddressBits(
            high: rawWord(frame, start + 24, count: 8), low: rawWord(frame, start + 32, count: 8), isIPv6: true)
    } else {
        return nil
    }
    var sourcePort: UInt16 = 0
    var destinationPort: UInt16 = 0
    if !fragment && (proto == 6 || proto == 17) {
        guard count >= header + (proto == 6 ? 20 : 8) else { return nil }
        sourcePort = be16(frame, start + header)
        destinationPort = be16(frame, start + header + 2)
    }
    let outbound = direction == .outbound
    return PacketInfo(
        proto: proto, local: outbound ? source : destination, localPort: outbound ? sourcePort : destinationPort,
        remote: outbound ? destination : source, remotePort: outbound ? destinationPort : sourcePort,
        ipLength: min(total, count), direction: direction)
}

/// 14 bytes of Ethernet, 4 bytes of utun address family in either byte order, or none. On an Ethernet interface the
/// answer is known. Elsewhere a header counts only when the IP packet after it is a plausible size for the frame.
private func linkHeaderLength(_ frame: UnsafeRawBufferPointer, link: LinkLayer) -> Int {
    if link == .ethernet { return 14 }
    let isEthernetIP =
        frame.count >= 14 && (frame[12] == 0x08 && frame[13] == 0x00 || frame[12] == 0x86 && frame[13] == 0xdd)
    if isEthernetIP, ipFits(frame, at: 14) { return 14 }
    if frame.count >= 4 {
        let family = (frame[0], frame[1], frame[2], frame[3])
        let isFamily =
            family == (0, 0, 0, 2) || family == (0, 0, 0, 30) || family == (2, 0, 0, 0) || family == (30, 0, 0, 0)
        if isFamily, ipFits(frame, at: 4) { return 4 }
    }
    return 0
}

/// An IPv4 or IPv6 header starts at `offset` and its total length fits in what the frame holds after it.
private func ipFits(_ frame: UnsafeRawBufferPointer, at offset: Int) -> Bool {
    let count = frame.count - offset
    guard count >= 20 else { return false }
    switch frame[offset] >> 4 {
    case 4:
        let total = Int(be16(frame, offset + 2))
        return total >= 20 && total <= count
    case 6:
        return count >= 40 && 40 + Int(be16(frame, offset + 4)) <= count
    default:
        return false
    }
}

private func be16(_ frame: UnsafeRawBufferPointer, _ offset: Int) -> UInt16 {
    UInt16(frame[offset]) << 8 | UInt16(frame[offset + 1])
}

private func rawWord(_ frame: UnsafeRawBufferPointer, _ offset: Int, count: Int) -> UInt64 {
    var value: UInt64 = 0
    for index in offset..<offset + count { value = value << 8 | UInt64(frame[index]) }
    return value
}

private func word(_ bytes: [UInt8], _ offset: Int, count: Int) -> UInt64 {
    bytes[offset..<offset + count].reduce(0) { $0 << 8 | UInt64($1) }
}
