import Foundation
import LeashCore
import Security

extension CodeSigning {
    /// True when the app at `url` is `identifier` signed by `team`, or by Apple itself for "apple", so it may lend its name and icon.
    static func isSigned(appAt url: URL, identifier: String, team: String) -> Bool {
        let text =
            team == "apple" ? appleRequirement(identifier: identifier) : requirement(identifier: identifier, team: team)
        var requirement: SecRequirement?
        guard let text, let code = staticCode(url),
            SecRequirementCreateWithString(text as CFString, [], &requirement) == errSecSuccess, let requirement
        else { return false }
        // The signer is what counts here, so the app's files aren't hashed and a large app costs nothing.
        let flags = SecCSFlags(rawValue: kSecCSDoNotValidateResources | kSecCSDoNotValidateExecutable)
        return SecStaticCodeCheckValidity(code, flags, requirement) == errSecSuccess
    }

    /// The developer on the app's certificate. Read it only after `isSigned` checked the signer.
    static func developerName(ofAppAt url: URL) -> String? {
        var information: CFDictionary?
        let flags = SecCSFlags(rawValue: kSecCSSigningInformation)
        guard let code = staticCode(url), SecCodeCopySigningInformation(code, flags, &information) == errSecSuccess,
            let certificates = (information as? [String: Any])?[kSecCodeInfoCertificates as String]
                as? [SecCertificate],
            let leaf = certificates.first, let summary = SecCertificateCopySubjectSummary(leaf) as String?
        else { return nil }
        return DeveloperName.parse(certificateSummary: summary)
    }

    private static func staticCode(_ url: URL) -> SecStaticCode? {
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(url as CFURL, [], &code) == errSecSuccess else { return nil }
        return code
    }
}
