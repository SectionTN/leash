import NetworkExtension

/// Lets every flow through.
@objc(FilterDataProvider)
final class FilterDataProvider: NEFilterDataProvider, @unchecked Sendable {
    override func startFilter(completionHandler: @escaping (Error?) -> Void) {
        completionHandler(nil)
    }

    override func stopFilter(with reason: NEProviderStopReason, completionHandler: @escaping () -> Void) {
        completionHandler()
    }

    override func handleNewFlow(_ flow: NEFilterFlow) -> NEFilterNewFlowVerdict {
        .allow()
    }
}
