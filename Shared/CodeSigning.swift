import Foundation
import Security

enum CodeSigning {
    /// The certificate extension Apple puts on the Mac App Store's signing certificate.
    private static let appStoreLeaf = "certificate leaf[field.1.2.840.113635.100.6.1.9]"

    /// The certificate extension Apple puts on TestFlight's signing certificate.
    private static let testFlightLeaf = "certificate leaf[field.1.2.840.113635.100.6.1.25.1]"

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

    /// Met only by Leash's other half from this process's team, signed directly or by the App Store or TestFlight.
    static func requirement(identifier: String) -> String? {
        guard let team = ownTeamIdentifier(), isValid(identifier, team) else { return nil }
        // Apple re-signs any developer's code with these leaves, so the team must come from the profile's entitlement.
        let resigned = "(\(appStoreLeaf) or \(testFlightLeaf)) and \(teamEntitlement) = \"\(team)\""
        return "anchor apple generic and identifier \"\(identifier)\" and (\(teamLeaf(team)) or (\(resigned)))"
    }

    /// Met by `identifier` under a certificate Apple issued to `team`, or re-signed by the App Store for its owner.
    static func requirement(identifier: String, team: String) -> String? {
        guard isValid(identifier, team) else { return nil }
        return "anchor apple generic and identifier \"\(identifier)\" and (\(appStoreLeaf) or \(teamLeaf(team)))"
    }

    private static let teamEntitlement = "entitlement[\"com.apple.developer.team-identifier\"]"

    private static func teamLeaf(_ team: String) -> String {
        "certificate leaf[subject.OU] = \"\(team)\""
    }

    private static func isValid(_ identifier: String, _ team: String) -> Bool {
        isQuotable(identifier) && team.count == 10 && team.allSatisfy { $0.isASCII && ($0.isUppercase || $0.isNumber) }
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
