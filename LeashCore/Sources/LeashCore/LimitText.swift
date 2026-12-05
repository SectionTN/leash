import Foundation

/// What the text of a daily limit field means.
public enum LimitEntry: Equatable, Sendable {
    case noLimit
    case limit(Bytes)
}

/// A daily limit typed and shown in whole megabytes, in the user's own number format.
public enum LimitText {
    /// 10 TB a day, past any plan and far from overflowing the byte count.
    public static let largestMegabytes = 10_000_000

    /// Empty text is no limit. Nil is text that isn't a whole figure from 1 to the largest.
    public static func parse(_ text: String, locale: Locale) -> LimitEntry? {
        let typed = text.trimmingCharacters(in: .whitespaces)
        guard !typed.isEmpty else { return .noLimit }
        guard let megabytes = try? Double(typed, format: .number.locale(locale)), megabytes == megabytes.rounded(),
            (1...Double(largestMegabytes)).contains(megabytes)
        else { return nil }
        return .limit(Bytes(megabytes) * .megabyte)
    }

    /// The limit in megabytes, and nothing for no limit.
    public static func text(_ limit: Bytes?, locale: Locale) -> String {
        limit.map { Int($0 / .megabyte).formatted(.number.locale(locale)) } ?? ""
    }
}
