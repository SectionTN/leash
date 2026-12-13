import Foundation
import LeashCore
import Network
import NetworkExtension

/// Counts every IP packet on the plan interface into the engine's meter. It allows every packet and never logs.
@objc(FilterPacketProvider)
final class FilterPacketProvider: NEFilterPacketProvider, @unchecked Sendable {
    override func startFilter(completionHandler: @escaping (Error?) -> Void) {
        let engine = Engine.shared
        packetHandler = { _, interface, direction, bytes, length in
            let plan = engine.planInterface.load(ordering: .relaxed)
            guard plan != 0, nw_interface_get_index(interface) == plan else { return .allow }
            let type = nw_interface_get_type(interface)
            guard
                let packet = parsePacket(
                    UnsafeRawBufferPointer(start: bytes, count: length),
                    direction: direction == .inbound ? .inbound : .outbound,
                    link: type == nw_interface_type_wifi || type == nw_interface_type_wired ? .ethernet : .detect)
            else { return .allow }
            if addressScope(of: packet.remote) == .local && !engine.countLocal.load(ordering: .relaxed) {
                return .allow
            }
            let now = Date()
            engine.meter.withMeter { meter in
                guard engine.planInterface.load(ordering: .relaxed) == plan else { return }
                meter.record(packet, at: now)
            }
            return .allow
        }
        engine.setPacketsRunning(true)
        completionHandler(nil)
    }

    override func stopFilter(with reason: NEProviderStopReason, completionHandler: @escaping () -> Void) {
        Engine.shared.setPacketsRunning(false)
        completionHandler()
    }
}
