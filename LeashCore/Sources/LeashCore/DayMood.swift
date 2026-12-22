/// How today stands, which decides the colour behind it.
public enum DayMood: Equatable, Sendable {
    case room, low, spent, paused, off, noPlan, offline, attention
}

extension LeashStatus {
    public var mood: DayMood {
        switch self {
        case .paused: .paused
        case .filterOff: .off
        case .notPlan: .noPlan
        case .loading, .checkingNetwork, .notConnected, .unidentified: .offline
        case .setupNeeded: .room
        case .unreachable: .attention
        case .onPlan(let digest): digest.mood
        }
    }
}

extension PlanDigest {
    /// Count-only cuts nothing, so a day with nothing left reads as low there.
    public var mood: DayMood {
        if isOver { return countOnly ? .low : .spent }
        return isLow ? .low : .room
    }
}
