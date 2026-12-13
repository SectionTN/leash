import AppKit
import ServiceManagement

/// Opens System Settings where the user turns the extension on, as close to the switch as macOS allows.
enum SystemSettingsLink {
    /// Lands on the Network Extensions list on macOS 15 and later. macOS opens any pane URL, so a wrong one can't be detected.
    private static let networkExtensions =
        "x-apple.systempreferences:com.apple.ExtensionsPreferences?extensionPointIdentifier=com.apple.system_extension.network_extension.extension-point"

    @MainActor static func openNetworkExtensions() {
        #if DEBUG
            if Demo.isOn { return }
        #endif
        if let url = URL(string: networkExtensions), NSWorkspace.shared.open(url) { return }
        SMAppService.openSystemSettingsLoginItems()
    }
}
