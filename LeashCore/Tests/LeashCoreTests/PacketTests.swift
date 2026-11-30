import Network
import Testing

@testable import LeashCore

enum Link {
    case ethernet, utun, none
}

/// A frame as the packet filter hands it over: a link header, then the IP packet.
func frame(link: Link, ip: [UInt8]) -> [UInt8] {
    let isIPv6 = ip[0] >> 4 == 6
    switch link {
    case .ethernet:
        let macs: [UInt8] = [0x5e, 0xcc, 0xf5, 0x31, 0x65, 0xb1, 0xfe, 0x08, 0x20, 0x8f, 0x9b, 0xf3]
        return macs + (isIPv6 ? [0x86, 0xdd] : [0x08, 0x00]) + ip
    case .utun:
        return [0, 0, 0, isIPv6 ? 30 : 2] + ip
    case .none:
        return ip
    }
}

func be16(_ value: Int) -> [UInt8] { [UInt8(value >> 8 & 0xff), UInt8(value & 0xff)] }

func transport(proto: UInt8, sourcePort: UInt16, destinationPort: UInt16, payload: Int, tcpHeaderWords: UInt8)
    -> [UInt8]
{
    let ports = be16(Int(sourcePort)) + be16(Int(destinationPort))
    switch proto {
    case 6:
        let options = [UInt8](repeating: 0, count: Int(tcpHeaderWords) * 4 - 20)
        return ports + [0, 0, 0, 1, 0, 0, 0, 1, tcpHeaderWords << 4, 0x18, 0xff, 0xff, 0, 0, 0, 0] + options
            + [UInt8](repeating: 0, count: payload)
    case 17:
        return ports + be16(8 + payload) + [0, 0] + [UInt8](repeating: 0, count: payload)
    default:
        return [UInt8](repeating: 0, count: payload)
    }
}

func ipv4(
    proto: UInt8, source: [UInt8], destination: [UInt8], sourcePort: UInt16 = 0, destinationPort: UInt16 = 0,
    payload: Int = 0, tcpHeaderWords: UInt8 = 5, fragmentOffset: Int = 0
) -> [UInt8] {
    let body = transport(
        proto: proto, sourcePort: sourcePort, destinationPort: destinationPort, payload: payload,
        tcpHeaderWords: tcpHeaderWords)
    return [0x45, 0] + be16(20 + body.count) + [0, 0] + be16(fragmentOffset & 0x1fff) + [64, proto, 0, 0]
        + source + destination + body
}

func ipv6(
    next: UInt8, source: [UInt8], destination: [UInt8], sourcePort: UInt16 = 0, destinationPort: UInt16 = 0,
    payload: Int = 0
) -> [UInt8] {
    let body = transport(
        proto: next, sourcePort: sourcePort, destinationPort: destinationPort, payload: payload, tcpHeaderWords: 5)
    return [0x60, 0, 0, 0] + be16(body.count) + [next, 64] + source + destination + body
}

func parse(_ bytes: [UInt8], _ direction: TrafficDirection) -> PacketInfo? {
    bytes.withUnsafeBytes { parsePacket($0, direction: direction) }
}

let mac: [UInt8] = [10, 99, 66, 67]
let anthropic: [UInt8] = [160, 79, 104, 10]
let v6Local = Array(IPv6Address("2a01:e0a:1:2::5")!.rawValue)
let v6Remote = Array(IPv6Address("2606:4700::6810:84e5")!.rawValue)

struct PacketTests {
    let tcpOut = ipv4(
        proto: 6, source: mac, destination: anthropic, sourcePort: 49530, destinationPort: 443, payload: 100)

    @Test func ethernetIPv4TCPOutbound() {
        let packet = parse(frame(link: .ethernet, ip: tcpOut), .outbound)
        #expect(packet?.proto == 6)
        #expect(packet?.ipLength == 140)
        #expect(packet?.localPort == 49530)
        #expect(packet?.remotePort == 443)
        #expect(packet?.local == IPAddressBits(bytes: mac))
        #expect(packet?.remote == IPAddressBits(bytes: anthropic))
        #expect(packet?.direction == .outbound)
    }

    @Test func inboundSwapsLocalAndRemote() {
        let packet = parse(frame(link: .ethernet, ip: tcpOut), .inbound)
        #expect(packet?.localPort == 443)
        #expect(packet?.remotePort == 49530)
        #expect(packet?.remote == IPAddressBits(bytes: mac))
    }

    @Test func utunAndBareIPHeadersAreSkipped() {
        let ethernet = parse(frame(link: .ethernet, ip: tcpOut), .outbound)
        #expect(ethernet != nil)
        #expect(parse(frame(link: .utun, ip: tcpOut), .outbound) == ethernet)
        #expect(parse(frame(link: .none, ip: tcpOut), .outbound) == ethernet)
    }

    @Test func bareIPv4WhoseSourceLooksLikeAnEthernetTypeIsStillBareIP() {
        let ip = ipv4(
            proto: 6, source: [8, 0, 69, 1], destination: mac, sourcePort: 443, destinationPort: 49530, payload: 30)
        let packet = parse(frame(link: .none, ip: ip), .inbound)
        #expect(packet?.ipLength == 70)
        #expect(packet?.remote == IPAddressBits(bytes: [8, 0, 69, 1]))
        #expect(packet?.localPort == 49530)
    }

    @Test func tcpOptionsDontChangeTheIPLength() {
        let withOptions = ipv4(
            proto: 6, source: mac, destination: anthropic, sourcePort: 1, destinationPort: 2, payload: 10,
            tcpHeaderWords: 8)
        #expect(parse(frame(link: .ethernet, ip: withOptions), .outbound)?.ipLength == 20 + 32 + 10)
    }

    @Test func ipv6UDP() {
        let ip = ipv6(
            next: 17, source: v6Local, destination: v6Remote, sourcePort: 53696, destinationPort: 443, payload: 50)
        let packet = parse(frame(link: .ethernet, ip: ip), .outbound)
        #expect(packet?.ipLength == 98)
        #expect(packet?.localPort == 53696)
        #expect(packet?.remotePort == 443)
        #expect(packet?.remote == IPAddressBits(bytes: v6Remote))
        #expect(packet?.remote.isIPv6 == true)
    }

    @Test func ipv6OtherNextHeaderKeepsLengthButNoPorts() {
        let ip = ipv6(next: 58, source: v6Local, destination: v6Remote, payload: 24)
        let packet = parse(frame(link: .ethernet, ip: ip), .inbound)
        #expect(packet?.ipLength == 64)
        #expect(packet?.localPort == 0)
        #expect(packet.flatMap(ConnectionKey.init) == nil)
    }

    @Test func fragmentKeepsLengthButNoPorts() {
        let ip = ipv4(proto: 17, source: mac, destination: anthropic, payload: 1000, fragmentOffset: 185)
        let packet = parse(frame(link: .ethernet, ip: ip), .outbound)
        #expect(packet?.ipLength == 1028)
        #expect(packet?.localPort == 0)
        #expect(packet?.remotePort == 0)
        #expect(packet.flatMap(ConnectionKey.init) == nil)
    }

    @Test func truncatedFramesReturnNil() {
        #expect(parse(Array(tcpOut.prefix(19)), .outbound) == nil)
        #expect(parse(Array(tcpOut.prefix(30)), .outbound) == nil)
        #expect(parse(frame(link: .ethernet, ip: Array(tcpOut.prefix(30))), .outbound) == nil)
        #expect(parse([], .outbound) == nil)
    }

    @Test func byteLevelScopeMatchesTheStringOne() {
        let texts = [
            "10.0.0.1", "192.168.1.1", "172.31.255.255", "172.32.0.1", "100.64.0.1", "8.8.8.8", "127.0.0.1",
            "224.0.0.251", "255.255.255.255", "0.0.0.0", "::1", "::", "fe80::1", "fd00::1", "ff02::fb",
            "2606:4700::1", "::ffff:10.0.0.1", "::ffff:8.8.8.8",
        ]
        for text in texts {
            let bytes = IPv4Address(text).map { Array($0.rawValue) } ?? Array(IPv6Address(text)!.rawValue)
            #expect(addressScope(of: IPAddressBits(bytes: bytes)!) == addressScope(of: text), "\(text)")
        }
    }

    @Test func mappedIPv6BecomesIPv4() {
        let mapped = Array(IPv6Address("::ffff:160.79.104.10")!.rawValue)
        #expect(IPAddressBits(bytes: mapped) == IPAddressBits(bytes: anthropic))
        #expect(IPAddressBits(bytes: [1, 2, 3]) == nil)
    }

    @Test func udpKeyIgnoresTheRemote() {
        let first = ipv4(proto: 17, source: mac, destination: anthropic, sourcePort: 5353, destinationPort: 443)
        let second = ipv4(proto: 17, source: mac, destination: [1, 1, 1, 1], sourcePort: 5353, destinationPort: 53)
        let a = parse(first, .outbound).flatMap(ConnectionKey.init)
        let b = parse(second, .outbound).flatMap(ConnectionKey.init)
        #expect(a != nil)
        #expect(a == b)
        #expect(a == .udp(localPort: 5353))
    }

    @Test func tcpKeyNamesTheRemote() {
        let key = parse(tcpOut, .outbound).flatMap(ConnectionKey.init)
        #expect(key == .tcp(localPort: 49530, remote: IPAddressBits(bytes: anthropic)!, remotePort: 443))
        #expect(
            parse(ipv4(proto: 1, source: mac, destination: anthropic), .outbound).flatMap(ConnectionKey.init) == nil)
    }
}

struct PacketLinkLayerTests {
    let anthropic: [UInt8] = [160, 79, 104, 10]
    let mac: [UInt8] = [10, 99, 66, 67]

    /// A gateway MAC starting 4c:22 with bytes 2-3 equal to the frame size looks like a bare IPv4 header.
    func confusingFrame() -> [UInt8] {
        let payload = 1514 - 14 - 40
        let ip = ipv4(
            proto: 6, source: mac, destination: anthropic, sourcePort: 50000, destinationPort: 443, payload: payload)
        let macs: [UInt8] = [0x4c, 0x22, 0x05, 0xea, 0x11, 0x22, 0xfe, 0x08, 0x20, 0x8f, 0x9b, 0xf3]
        return macs + [0x08, 0x00] + ip
    }

    @Test func ethernetFrameIsReadAsEthernetOnAnEthernetInterface() {
        let packet = confusingFrame().withUnsafeBytes { parsePacket($0, direction: .outbound, link: .ethernet) }
        #expect(packet?.proto == 6)
        #expect(packet?.ipLength == 1500)
        #expect(packet?.remotePort == 443)
    }

    @Test func detectionPrefersAValidEthernetFrame() {
        let packet = confusingFrame().withUnsafeBytes { parsePacket($0, direction: .outbound, link: .detect) }
        #expect(packet?.proto == 6)
        #expect(packet?.remotePort == 443)
    }

    @Test func aFrameCountsOnlyTheBytesItCarries() {
        var ip = ipv4(proto: 6, source: mac, destination: anthropic, sourcePort: 1, destinationPort: 2, payload: 20)
        ip[2] = 0xff
        ip[3] = 0xff
        let packet = frame(link: .ethernet, ip: ip).withUnsafeBytes {
            parsePacket($0, direction: .inbound, link: .ethernet)
        }
        #expect(packet?.ipLength == 60)
    }
}
