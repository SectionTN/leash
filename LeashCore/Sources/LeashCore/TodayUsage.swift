import Foundation

/// Today's bytes per app on one plan. A later day starts again from zero.
public struct TodayUsage: Equatable, Sendable {
    public private(set) var day: CalendarDay
    public private(set) var perApp: [AppKey: UsageTotals]

    public init(day: CalendarDay, perApp: [AppKey: UsageTotals] = [:]) {
        self.day = day
        self.perApp = perApp
    }

    public var total: UsageTotals {
        perApp.values.reduce(.zero) {
            UsageTotals(bytesIn: $0.bytesIn.saturatingAdd($1.bytesIn), bytesOut: $0.bytesOut.saturatingAdd($1.bytesOut))
        }
    }

    /// Adds drained bytes, starting a new day first when `date` falls on a later one.
    public mutating func add(_ drained: [AppKey: UsageTotals], at date: Date, calendar: Calendar) {
        let today = CalendarDay(date, calendar: calendar)
        if today != day {
            day = today
            perApp = [:]
        }
        for (app, bytes) in drained {
            let current = perApp[app] ?? .zero
            perApp[app] = UsageTotals(
                bytesIn: current.bytesIn.saturatingAdd(bytes.bytesIn),
                bytesOut: current.bytesOut.saturatingAdd(bytes.bytesOut))
        }
    }
}

/// Bytes added to one plan's allowance for one day.
public func dayTopUp(_ topUps: [TopUp], planID: UUID, day: CalendarDay) -> Bytes {
    topUps.filter { $0.planID == planID && $0.day == day && $0.app == nil }.reduce(0) { $0.saturatingAdd($1.bytes) }
}

/// Bytes added to each app's own limit on one plan for one day.
public func appTopUps(_ topUps: [TopUp], planID: UUID, day: CalendarDay) -> [AppKey: Bytes] {
    var perApp: [AppKey: Bytes] = [:]
    for topUp in topUps where topUp.planID == planID && topUp.day == day {
        guard let app = topUp.app else { continue }
        perApp[app] = (perApp[app] ?? 0).saturatingAdd(topUp.bytes)
    }
    return perApp
}
