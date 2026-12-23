import Foundation

/// Keep edits on their original network for the lifetime of the setup form.
public struct NetworkPlanDrafts: Sendable {
    private var drafts: [NetworkID: PlanDraft] = [:]

    public init() {}

    public subscript(network: NetworkID) -> PlanDraft {
        get { drafts[network] ?? PlanDraft() }
        set { drafts[network] = newValue }
    }
}

/// The plan fields as the user types them, read on every keystroke. Sizes are in decimal gigabytes, as carriers state them.
public struct PlanDraft: Equatable, Sendable {
    /// No carrier sells more, and it keeps the byte count far from overflowing.
    private static let largestGB = 1_000_000.0

    public var name = ""
    public var newApps: NewAppPolicy?
    public var sizeText = ""
    public var periodText = "30"
    public var startDate = Date()
    /// Empty leaves Leash's count as it is.
    public var usedText = ""
    private enum UsageEntry: Equatable, Sendable {
        case period(PlanPeriod)
        case missingDuration(enteredAt: Date, startDay: CalendarDay)
    }

    private var usageEntry: UsageEntry?

    /// Resolve a missing duration from the whole field, even when the first digit is valid on its own.
    public var usagePeriod: PlanPeriod? {
        get {
            switch usageEntry {
            case .period(let period): period
            case .missingDuration(let date, let start):
                proposedPlan(startingOn: start)?.period(containing: date, calendar: .leash)
            case nil: nil
            }
        }
        set { usageEntry = newValue.map(UsageEntry.period) }
    }
    /// Figures are read and written the way this locale writes numbers.
    public let locale: Locale

    public init(locale: Locale = .autoupdatingCurrent) {
        self.locale = locale
    }

    /// The plan as saved, with Already used empty so an edit keeps the user's correction.
    public init(plan: Plan, locale: Locale = .autoupdatingCurrent) {
        self.init(locale: locale)
        name = plan.name
        newApps = plan.newApps
        sizeText = Self.fieldText(plan.size, locale: locale)
        periodText = plan.periodDays.formatted(.number.grouping(.never).locale(locale))
        startDate = plan.startDay.start(in: .leash)
    }

    public var trimmedName: String { name.trimmingCharacters(in: .whitespaces) }
    public var sizeGB: Double? { gigabytes(sizeText).flatMap { Self.bytes($0) > 0 ? $0 : nil } }
    public var periodDays: Int? {
        numberInField(periodText, locale: locale).flatMap {
            (1...366).contains($0) && $0 == $0.rounded() ? Int($0) : nil
        }
    }
    /// Nil for an empty field, and for text that isn't a figure from 0 to the largest size.
    public var usedGB: Double? { gigabytes(usedText) }

    /// Remember the dates when the user enters the figure, even if the other fields are still empty.
    public mutating func setUsedText(_ text: String, at now: Date) {
        usedText = text
        if used() == nil {
            usageEntry = nil
        } else if let proposedPlan {
            usageEntry = .period(proposedPlan.period(containing: now, calendar: .leash))
        } else {
            usageEntry = .missingDuration(enteredAt: now, startDay: startDay)
        }
    }

    /// Once editing ends, changing the duration again must not move the figure to another period.
    public mutating func finishEditingDuration() {
        guard case .missingDuration = usageEntry, let usagePeriod else { return }
        usageEntry = .period(usagePeriod)
    }

    private var proposedPlan: Plan? { proposedPlan(startingOn: startDay) }

    private func proposedPlan(startingOn startDay: CalendarDay) -> Plan? {
        guard let periodDays else { return nil }
        return Plan(name: trimmedName, size: size, periodDays: periodDays, startDay: startDay, newApps: newApps)
    }

    public func usageNeedsReview(at now: Date) -> Bool {
        guard used() != nil, let proposedPlan else { return false }
        return !usageMatches(proposedPlan, at: now, calendar: .leash)
    }

    /// A new plan has no measured traffic to subtract from the carrier's figure.
    public func newPlan(on network: NetworkID, at now: Date) -> Plan? {
        guard isValid(), let plan = proposedPlan?.with(networks: [network]),
            usageMatches(plan, at: now, calendar: .leash)
        else { return nil }
        guard let used = used() else { return plan }
        let start = plan.periodStartDay(containing: now, calendar: .leash)
        return plan.with(correction: UsageCorrection(periodStart: start, bytes: used))
    }

    /// Preview the billing period while typing. Save still requires valid fields.
    public func revising(_ plan: Plan, now: Date, calendar: Calendar) -> Plan {
        var revised = plan.edited(
            name: trimmedName, size: size, periodDays: periodDays ?? plan.periodDays, startDay: startDay,
            on: now, calendar: calendar)
        revised.newApps = newApps
        return revised
    }

    public func usageMatches(_ plan: Plan, at now: Date, calendar: Calendar) -> Bool {
        used() == nil || usagePeriod == plan.period(containing: now, calendar: calendar)
    }

    /// Callers can omit Already used when the field is unavailable.
    public func isValid(usedEnabled: Bool = true) -> Bool {
        let usedIsEmpty = usedText.trimmingCharacters(in: .whitespaces).isEmpty
        return !trimmedName.isEmpty && sizeGB != nil && periodDays != nil
            && (!usedEnabled || usedIsEmpty || usedGB != nil)
    }

    public var size: Bytes { Self.bytes(sizeGB ?? 0) }
    public var startDay: CalendarDay { CalendarDay(startDate, calendar: .leash) }

    /// Nil while the field is off or empty.
    public func used(usedEnabled: Bool = true) -> Bytes? {
        usedEnabled ? usedGB.map(Self.bytes) : nil
    }

    /// What a new plan gives. Nil until the fields make one.
    public func sum(now: Date) -> PlanSum? {
        guard isValid(), let plan = proposedPlan, usageMatches(plan, at: now, calendar: .leash) else { return nil }
        return PlanSum(plan: plan, usedBeforeToday: used() ?? 0, on: now, calendar: .leash)
    }

    /// What an edited plan gives. Nil until its fields make a plan and its data is known, in total and since midnight.
    public func sum(editing plan: Plan, counted: Bytes?, today: Bytes?, now: Date) -> PlanSum? {
        let edited = revising(plan, now: now, calendar: .leash)
        guard isValid(), usageMatches(edited, at: now, calendar: .leash), let used = used() ?? counted, let today
        else { return nil }
        return PlanSum(
            plan: edited, usedBeforeToday: max(0, used.saturatingAdd(-today)), on: now, calendar: .leash)
    }

    /// "13 GB left for 13 days. About 1 GB a day." Nil until the fields make a plan.
    public func sumLine(now: Date, wording: Wording) -> String? { sum(now: now)?.sentence(wording) }

    /// The figure a size field holds, exact to the byte, so a field left alone saves what it had.
    public static func fieldText(_ bytes: Bytes, locale: Locale = .autoupdatingCurrent) -> String {
        (Double(bytes) / Double(Bytes.gigabyte)).formatted(
            .number.precision(.fractionLength(0...9)).grouping(.never).locale(locale))
    }

    /// Leash's own count, shown in an empty Already used field, in GB with one decimal place.
    public static func usedHint(_ bytes: Bytes, locale: Locale = .autoupdatingCurrent) -> String {
        (Double(max(0, bytes)) / Double(Bytes.gigabyte)).formatted(
            .number.precision(.fractionLength(0...1)).locale(locale))
    }

    /// A figure in the user's own decimal format, from 0 to the largest size.
    private func gigabytes(_ text: String) -> Double? {
        numberInField(text, locale: locale).flatMap { (0...Self.largestGB).contains($0) ? $0 : nil }
    }

    private static func bytes(_ gigabytes: Double) -> Bytes {
        Bytes((gigabytes * Double(Bytes.gigabyte)).rounded())
    }
}
