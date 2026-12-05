import Foundation

/// The developer's name from a signing certificate's summary.
public enum DeveloperName {
    private static let prefix = "Developer ID Application: "

    /// "Developer ID Application: Tinyspeck, Inc. (BQR82RBBHL)" gives "Tinyspeck, Inc.". App Store and Apple certificates carry no developer name.
    public static func parse(certificateSummary summary: String) -> String? {
        guard summary.hasPrefix(prefix) else { return nil }
        var name = summary.dropFirst(prefix.count)
        if name.hasSuffix(")"), let open = name.lastIndex(of: "(") { name = name[..<open] }
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? nil : trimmed
    }
}
