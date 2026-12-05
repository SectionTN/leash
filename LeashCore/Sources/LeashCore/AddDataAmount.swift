/// The amounts an Add button can add for today, as Settings offers them.
public enum AddDataAmount {
    public static let choices: [Bytes] = [100 * .megabyte, 200 * .megabyte, 500 * .megabyte, .gigabyte]
    public static let standard: Bytes = .defaultTopUp

    /// A saved value that isn't one of the choices, none included, reads as the standard amount.
    public static func amount(saved: Int) -> Bytes {
        choices.first { $0 == Bytes(saved) } ?? standard
    }

    /// "Add 200 MB"
    public static func buttonTitle(_ amount: Bytes, wording: Wording) -> String {
        "Add \(wording.bytes(amount))"
    }
}
