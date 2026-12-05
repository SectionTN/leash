import Foundation
import LeashCore

/// The plan fields as the user types them, read on every keystroke. Sizes are in decimal gigabytes, as carriers state them.
struct PlanDraft {
    /// No carrier sells more, and it keeps the byte count far from overflowing.
    private static let largestGB = 1_000_000.0

    var name = ""
    var sizeText = ""
    var periodText = "30"
    var startDate = Date()
    var usedText = ""

    var sizeGB: Double? { Self.gigabytes(sizeText).flatMap { $0 > 0 ? $0 : nil } }
    var periodDays: Int? { (try? Int(periodText, format: .number)).flatMap { (1...366).contains($0) ? $0 : nil } }
    /// Empty means no correction.
    var usedGB: Double? { Self.gigabytes(usedText) }

    var isValid: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty && sizeGB != nil && periodDays != nil
            && (usedText.isEmpty || usedGB != nil)
    }

    var size: Bytes { Self.bytes(sizeGB ?? 0) }
    var used: Bytes? { usedGB.map(Self.bytes) }
    var startDay: CalendarDay { CalendarDay(startDate, calendar: .autoupdatingCurrent) }

    /// "13 GB left for 13 days. About 1 GB a day." Nil until the fields make a plan.
    func sumLine(now: Date, wording: Wording) -> String? {
        guard isValid, let periodDays else { return nil }
        let calendar = Calendar.autoupdatingCurrent
        let plan = Plan(name: name, size: size, periodDays: periodDays, startDay: startDay)
        let usedBefore = used ?? 0
        return wording.setupSumLine(
            left: max(0, size.saturatingAdd(-usedBefore)), days: plan.daysLeft(on: now, calendar: calendar),
            perDay: plan.dailyAllowance(usedBeforeToday: usedBefore, on: now, calendar: calendar))
    }

    /// A figure in the user's own decimal format, from 0 to the largest size.
    private static func gigabytes(_ text: String) -> Double? {
        guard let value = try? Double(text, format: .number), (0...largestGB).contains(value) else { return nil }
        return value
    }

    private static func bytes(_ gigabytes: Double) -> Bytes {
        Bytes((gigabytes * Double(Bytes.gigabyte)).rounded())
    }
}
