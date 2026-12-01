import Foundation
import Security

enum CodeSigning {
    /// The certificate extension Apple puts on the Mac App Store's signing certificate.
    private static let appStoreLeaf = "certificate leaf[field.1.2.840.113635.100.6.1.9]"

    /// The team that signed this process, read from its own signature.
    static func ownTeamIdentifier() -> String? {
        var code: SecCode?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let code else { return nil }
        var staticCode: SecStaticCode?
        guard SecCodeCopyStaticCode(code, [], &staticCode) == errSecSuccess, let staticCode else { return nil }
        var info: CFDictionary?
        let flags = SecCSFlags(rawValue: kSecCSSigningInformation)
        guard SecCodeCopySigningInformation(staticCode, flags, &info) == errSecSuccess else { return nil }
        return (info as? [String: Any])?[kSecCodeInfoTeamIdentifier as String] as? String
    }

    /// Met only by code with this identifier, signed by this process's own team. Nil when this process has no team.
    static func requirement(identifier: String) -> String? {
        ownTeamIdentifier().flatMap { requirement(identifier: identifier, team: $0) }
    }

    /// Met by `identifier` under a certificate Apple issued to `team`, or re-signed by the App Store for its owner.
    static func requirement(identifier: String, team: String) -> String? {
        guard isQuotable(identifier), team.count == 10,
            team.allSatisfy({ $0.isASCII && ($0.isUppercase || $0.isNumber) })
        else { return nil }
        return
            "anchor apple generic and identifier \"\(identifier)\" and (\(appStoreLeaf) or certificate leaf[subject.OU] = \"\(team)\")"
    }

    /// Met by `identifier` signed by Apple itself.
    static func appleRequirement(identifier: String) -> String? {
        isQuotable(identifier) ? "anchor apple and identifier \"\(identifier)\"" : nil
    }

    /// Letters, digits, dots, dashes, underscores and spaces, so the identifier can't close its quotes.
    private static func isQuotable(_ identifier: String) -> Bool {
        !identifier.isEmpty
            && identifier.unicodeScalars.allSatisfy {
                $0.isASCII && (CharacterSet.alphanumerics.contains($0) || "._- ".unicodeScalars.contains($0))
            }
    }
}
