import Foundation

/// An update of an extension that already works, reported beside its phase so the filter never looks broken.
public enum ExtensionUpdateState: Equatable, Sendable {
    case updating(BundleVersion)
    case waitingForApproval, needsRestart, failed, wrongFolder
    /// This copy of Leash is older than the extension macOS runs, so it leaves the extension alone.
    case newerInstalled

    /// A pending restart waits for the restart, a newer extension stays newer and a matching one clears the rest.
    public static func afterCheck(
        _ current: Self?, installed: BundleVersion?, embedded: BundleVersion?, waiting: Bool
    ) -> Self? {
        if current == .needsRestart { return current }
        guard let installed, let embedded else { return nil }
        switch BundleVersion.order(installed, embedded) {
        case .orderedDescending: return .newerInstalled
        case .orderedSame: return nil
        case .orderedAscending, nil:
            if waiting { return .waitingForApproval }
            switch current {
            case .failed?, .wrongFolder?: return current
            default: return nil
            }
        }
    }
}

/// How an activation request ended.
public enum ActivationOutcome: Equatable, Sendable {
    case completed, afterReboot, needsApproval
    case refused(kept: BundleVersion)
    case failed(String, wrongFolder: Bool)
}

/// The phase to move to, nil to keep it, and the update row to show.
public struct ActivationResult: Equatable, Sendable {
    public var phase: ExtensionPhase?
    public var update: ExtensionUpdateState?

    public init(phase: ExtensionPhase?, update: ExtensionUpdateState?) {
        self.phase = phase
        self.update = update
    }
}

extension ExtensionPhase {
    /// Replacing a working extension keeps the phase, since the old build filters until the new one runs.
    public func after(
        _ outcome: ActivationOutcome, replacingActive: Bool, embedded: BundleVersion?, now: Date
    ) -> ActivationResult {
        switch outcome {
        case .completed: return ActivationResult(phase: .active, update: nil)
        case .refused(let kept):
            let update = ExtensionUpdateState.afterCheck(nil, installed: kept, embedded: embedded, waiting: false)
            return ActivationResult(phase: .active, update: update)
        case .afterReboot where replacingActive: return ActivationResult(phase: nil, update: .needsRestart)
        case .afterReboot: return ActivationResult(phase: .needsRestart, update: nil)
        case .needsApproval where replacingActive: return ActivationResult(phase: nil, update: .waitingForApproval)
        case .needsApproval:
            if case .waitingForApproval = self { return ActivationResult(phase: nil, update: nil) }
            return ActivationResult(phase: .waitingForApproval(since: now), update: nil)
        case .failed(_, let wrongFolder) where replacingActive:
            return ActivationResult(phase: nil, update: wrongFolder ? .wrongFolder : .failed)
        case .failed(let details, let wrongFolder):
            return ActivationResult(phase: wrongFolder ? .wrongFolder : .failed(details), update: nil)
        }
    }
}

extension BundleVersion {
    /// Marketing version first, then build, each one to three integers as Apple allows. Nil outside that format.
    public static func order(_ lhs: Self, _ rhs: Self) -> ComparisonResult? {
        guard let left = parts(lhs.short), let right = parts(rhs.short),
            let leftBuild = parts(lhs.build), let rightBuild = parts(rhs.build)
        else { return nil }
        return compare(left + leftBuild, right + rightBuild)
    }

    /// Three integers with missing parts as zero, so "4" and "4.0" are the same build.
    private static func parts(_ text: String) -> [UInt64]? {
        let pieces = text.split(separator: ".", omittingEmptySubsequences: false)
        guard (1...3).contains(pieces.count) else { return nil }
        var numbers: [UInt64] = []
        for piece in pieces {
            guard !piece.isEmpty, piece.allSatisfy(\.isASCII), piece.allSatisfy(\.isNumber),
                let number = UInt64(piece)
            else { return nil }
            numbers.append(number)
        }
        return numbers + Array(repeating: 0, count: 3 - numbers.count)
    }

    private static func compare(_ lhs: [UInt64], _ rhs: [UInt64]) -> ComparisonResult {
        for (left, right) in zip(lhs, rhs) where left != right {
            return left < right ? .orderedAscending : .orderedDescending
        }
        return .orderedSame
    }
}

/// When Leash replaces the extension macOS runs.
public enum ExtensionUpdate {
    /// Only one approved extension older than this app's. A first install stays in setup, which explains it.
    public static func atLaunch(enabled: [BundleVersion], waiting: Bool, embedded: BundleVersion?) -> Bool {
        guard enabled.count == 1, !waiting, let installed = enabled.first, let embedded else { return false }
        return BundleVersion.order(installed, embedded) == .orderedAscending
    }

    /// A newer build always replaces, the same or an unordered one when the user asks, an older one only when forced.
    public static func allowsReplacement(
        of existing: BundleVersion, with new: BundleVersion, userStarted: Bool, allowOlder: Bool
    ) -> Bool {
        switch BundleVersion.order(existing, new) {
        case .orderedAscending: true
        case .orderedDescending: allowOlder
        case .orderedSame, nil: userStarted
        }
    }
}
