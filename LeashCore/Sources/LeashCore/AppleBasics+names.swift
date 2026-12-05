extension AppleBasics {
    /// A name a person understands for the basics and Other, with the process name for those who look it up.
    public static func plainName(_ app: AppKey) -> String? {
        switch app {
        case .signed("apple", "com.apple.mDNSResponder"): "Website lookups (mDNSResponder)"
        case .signed("apple", "com.apple.trustd"): "Certificate checks (trustd)"
        case .signed("apple", "com.apple.apsd"): "Push notifications (apsd)"
        case .signed("apple", "com.apple.timed"): "Clock (timed)"
        case .other: "Other data"
        default: nil
        }
    }
}
