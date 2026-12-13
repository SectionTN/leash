import Foundation
import LeashCore
import Security

extension CodeSigning {
    /// Check the signer in the same order as the extension, without hashing the app's resources or executable.
    static func openAppSignature(ofAppAt url: URL) -> OpenAppSignature {
        func unreadable() -> OpenAppSignature {
            .unreadable(identifier: Bundle(url: url)?.bundleIdentifier)
        }
        var dictionary: CFDictionary?
        let flags = SecCSFlags(rawValue: kSecCSSigningInformation)
        guard let code = staticCode(url),
            SecCodeCopySigningInformation(code, flags, &dictionary) == errSecSuccess,
            let info = dictionary as? [String: Any]
        else { return unreadable() }
        guard let id = info[kSecCodeInfoIdentifier as String] as? String else {
            return .read(.unsigned, identifier: nil)
        }
        let signatureFlags = (info[kSecCodeInfoFlags as String] as? NSNumber)?.uint32Value ?? 0
        if signatureFlags & SecCodeSignatureFlags.adhoc.rawValue != 0 { return .read(.adHoc, identifier: id) }

        func matches(_ text: String?) -> Bool? {
            var requirement: SecRequirement?
            guard let text,
                SecRequirementCreateWithString(text as CFString, [], &requirement) == errSecSuccess, let requirement
            else { return nil }
            let checks = SecCSFlags(rawValue: kSecCSDoNotValidateResources | kSecCSDoNotValidateExecutable)
            switch SecStaticCodeCheckValidity(code, checks, requirement) {
            case errSecSuccess: return true
            case errSecCSReqFailed: return false
            default: return nil
            }
        }

        guard let apple = matches(appleRequirement(identifier: id)) else { return unreadable() }
        if apple { return .read(.apple, identifier: id) }
        if let team = info[kSecCodeInfoTeamIdentifier as String] as? String {
            guard let valid = matches(requirement(identifier: id, team: team)) else { return unreadable() }
            if valid { return .read(.team(team), identifier: id) }
        }
        return .read(.adHoc, identifier: id)
    }
}
