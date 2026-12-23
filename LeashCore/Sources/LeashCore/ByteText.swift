import Foundation

/// The one way the app writes a byte count: whole MB below 1 GB, then GB with one decimal place unless it is zero.
public enum ByteText {
    private enum Unit {
        case megabytes, gigabytes
    }

    /// Pass `.down` for a figure that is left, so Leash never promises data that isn't there.
    public static func short(
        _ bytes: Bytes, rounding: FloatingPointRoundingRule = .toNearestOrAwayFromZero,
        locale: Locale = .autoupdatingCurrent
    ) -> String {
        let figure = figure(bytes, rounding: rounding, locale: locale)
        return "\(figure.number) \(figure.unit)"
    }

    /// The same figure in two parts, for a list that sets the number larger than its unit.
    public static func figure(
        _ bytes: Bytes, rounding: FloatingPointRoundingRule = .toNearestOrAwayFromZero,
        locale: Locale = .autoupdatingCurrent
    ) -> (number: String, unit: String) {
        let (value, unit) = measure(bytes, rounding: rounding)
        return (number(value, locale: locale), unit == .gigabytes ? "GB" : "MB")
    }

    /// The same figure with its unit as words, for VoiceOver.
    public static func spoken(
        _ bytes: Bytes, rounding: FloatingPointRoundingRule = .toNearestOrAwayFromZero,
        locale: Locale = .autoupdatingCurrent
    ) -> String {
        let (value, unit) = measure(bytes, rounding: rounding)
        let name = unit == .gigabytes ? "gigabyte" : "megabyte"
        return "\(number(value, locale: locale)) \(value == 1 ? name : name + "s")"
    }

    /// Divides exact integers, so a count like 2.3 GB can't come out as 22.999 tenths and round down wrong.
    private static func measure(_ bytes: Bytes, rounding: FloatingPointRoundingRule) -> (Double, Unit) {
        let count = Double(max(0, bytes))
        let megabytes = (count / Double(Bytes.megabyte)).rounded(rounding)
        if megabytes < 1000 { return (megabytes, .megabytes) }
        return ((count / Double(Bytes.gigabyte / 10)).rounded(rounding) / 10, .gigabytes)
    }

    private static func number(_ value: Double, locale: Locale) -> String {
        value.formatted(.number.precision(.fractionLength(0...1)).locale(locale))
    }
}
