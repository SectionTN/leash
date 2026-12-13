import Foundation

/// Why the plan editor could not save all the requested changes.
public enum PlanEditFailure: Error, Equatable, Sendable {
    case invalidFields
    case planChanged
    case periodChanged
    case networkChanged
    case usageChanged
    case offline
    case unsupportedUsage
    case savingUsage
    case usageStorage
    case historyRefused
    case unsupportedPolicy
    case lastNetwork
    case saveFailed
    case incompleteEdit(removingNetworks: Bool)

    public init(history error: HistoryFailure) {
        switch error {
        case .unsupported: self = .unsupportedUsage
        case .unreachable: self = .offline
        case .refused: self = .historyRefused
        }
    }
}

extension PeriodSource {
    /// A correction must use the same live plan or saved count that the editor showed.
    public func correctionFailure(since displayed: PeriodSource) -> PlanEditFailure? {
        switch self {
        case .offline: .offline
        case .unsupported: .unsupportedUsage
        case .saving: .savingUsage
        case .storageFailed: .usageStorage
        case .live: displayed == self ? nil : .networkChanged
        case .history:
            if case .history = displayed {
                displayed == self ? nil : .usageChanged
            } else {
                .networkChanged
            }
        }
    }
}
