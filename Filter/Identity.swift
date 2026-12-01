import Foundation
import LeashCore
import Security
import Synchronization
import os

private let logger = Logger(subsystem: "me.sectiontn.leash", category: "identity")

/// The app behind a flow, from its audit token. Cached by pid and pid version, so a reused pid is looked up again.
final class IdentityCache: Sendable {
    private let cache = Mutex(ProcessCache<ProcessToken, AppKey>())

    func appKey(forAuditToken token: Data) -> AppKey? {
        guard token.count == MemoryLayout<audit_token_t>.size else { return nil }
        let key = ProcessToken(
            words: token.withUnsafeBytes { raw in
                (0..<8).map { raw.loadUnaligned(fromByteOffset: $0 * 4, as: UInt32.self) }
            })
        if let hit = cache.withLock({ $0[key] }) { return hit }
        guard let snapshot = Self.snapshot(token: token) else { return nil }
        let app = LeashCore.appKey(for: snapshot)
        cache.withLock { $0.insert(app, for: key, isRunning: Self.isRunning) }
        return app
    }

    /// The kernel refuses a token whose process exited, even when its pid now belongs to another one.
    private static func isRunning(_ process: ProcessToken) -> Bool {
        var audit = audit_token_t()
        withUnsafeMutableBytes(of: &audit) { raw in
            for (index, word) in process.words.enumerated() {
                raw.storeBytes(of: word, toByteOffset: index * 4, as: UInt32.self)
            }
        }
        return processPath(audit) != nil
    }

    private static let systemVolume = SystemVolume(
        firmlinks: (try? String(contentsOfFile: "/usr/share/firmlinks", encoding: .utf8)) ?? "")

    /// Reads the signature from disk, but trusts it only through requirements checked against the running process.
    private static func snapshot(token: Data) -> ProcessSnapshot? {
        var audit = audit_token_t()
        _ = withUnsafeMutableBytes(of: &audit) { token.copyBytes(to: $0) }
        guard let code = guest(token) else { return kernelSnapshot(audit, code: nil) }
        var staticCode: SecStaticCode?
        guard SecCodeCopyStaticCode(code, [], &staticCode) == errSecSuccess, let staticCode,
            let signature = signature(of: code, staticCode)
        else { return kernelSnapshot(audit, code: code) }
        var url: CFURL?
        SecCodeCopyPath(staticCode, [], &url)
        guard let path = processPath(audit) ?? (url as URL?)?.path else { return nil }
        return ProcessSnapshot(
            executablePath: path, signer: signature.signer, signingIdentifier: signature.identifier,
            outerBundle: outermostAppBundle(of: path).flatMap(validatedBundle))
    }

    /// Used when the sandbox blocks reading the executable: the kernel still knows its path and signing identifier.
    private static func kernelSnapshot(_ audit: audit_token_t, code: SecCode?) -> ProcessSnapshot? {
        guard let path = processPath(audit) else { return nil }
        let identifier = SecTaskCreateWithAuditToken(nil, audit).flatMap {
            SecTaskCopySigningIdentifier($0, nil) as String?
        }
        let signedByApple = code.flatMap { check($0, identifier.flatMap(CodeSigning.appleRequirement)) }
        logger.debug(
            "kernel identity \(identifier ?? "unsigned", privacy: .public), apple \(String(describing: signedByApple))")
        return .kernel(path: path, signingIdentifier: identifier, signedByApple: signedByApple, volume: systemVolume)
    }

    /// Apple first, then a team behind a certificate Apple issued. Nil when the running code couldn't be checked.
    private static func signature(
        of code: SecCode, _ staticCode: SecStaticCode
    ) -> (signer: Signer, identifier: String?)? {
        guard let info = signingInformation(staticCode) else { return nil }
        guard let identifier = info[kSecCodeInfoIdentifier as String] as? String else { return (.unsigned, nil) }
        let codeFlags = (info[kSecCodeInfoFlags as String] as? NSNumber)?.uint32Value ?? 0
        if codeFlags & SecCodeSignatureFlags.adhoc.rawValue != 0 { return (.adHoc, identifier) }
        guard let apple = check(code, CodeSigning.appleRequirement(identifier: identifier)) else { return nil }
        if apple { return (.apple, identifier) }
        if let team = info[kSecCodeInfoTeamIdentifier as String] as? String {
            guard let teamSigned = check(code, CodeSigning.requirement(identifier: identifier, team: team)) else {
                return nil
            }
            if teamSigned { return (.team(team), identifier) }
        }
        // Signed, but no certificate Apple issued vouches for this running code.
        return (.adHoc, identifier)
    }

    private static func guest(_ token: Data) -> SecCode? {
        var code: SecCode?
        let status = SecCodeCopyGuestWithAttributes(nil, [kSecGuestAttributeAudit: token] as CFDictionary, [], &code)
        return status == errSecSuccess ? code : nil
    }

    /// Whether the running process, still matching its file on disk, meets the requirement. Nil when that file is unreadable.
    private static func check(_ code: SecCode, _ requirement: String?) -> Bool? {
        var compiled: SecRequirement?
        guard let requirement, SecRequirementCreateWithString(requirement as CFString, [], &compiled) == errSecSuccess,
            let compiled
        else { return false }
        switch SecCodeCheckValidity(code, [], compiled) {
        case errSecSuccess: return true
        case errSecCSStaticCodeNotFound, errSecCSNoSuchCode, OSStatus(errSecErrnoBase)...OSStatus(errSecErrnoLimit):
            return nil
        default: return false
        }
    }

    /// The app a helper lives in, when a team signed it and its signature binds the Info.plist.
    private static func validatedBundle(_ path: String) -> BundleSignature? {
        var staticCode: SecStaticCode?
        guard SecStaticCodeCreateWithPath(URL(fileURLWithPath: path) as CFURL, [], &staticCode) == errSecSuccess,
            let staticCode, let info = signingInformation(staticCode), info[kSecCodeInfoPList as String] != nil,
            let identifier = info[kSecCodeInfoIdentifier as String] as? String,
            let team = info[kSecCodeInfoTeamIdentifier as String] as? String,
            let text = CodeSigning.requirement(identifier: identifier, team: team)
        else { return nil }
        var requirement: SecRequirement?
        let flags = SecCSFlags(rawValue: kSecCSDoNotValidateResources)
        guard SecRequirementCreateWithString(text as CFString, [], &requirement) == errSecSuccess,
            SecStaticCodeCheckValidity(staticCode, flags, requirement) == errSecSuccess
        else { return nil }
        return BundleSignature(signer: .team(team), identifier: identifier)
    }

    private static func signingInformation(_ staticCode: SecStaticCode) -> [String: Any]? {
        var info: CFDictionary?
        let flags = SecCSFlags(rawValue: kSecCSSigningInformation)
        guard SecCodeCopySigningInformation(staticCode, flags, &info) == errSecSuccess else { return nil }
        return info as? [String: Any]
    }

    /// The executable of the process the token names, so a pid reused after an exec can't answer for it.
    private static func processPath(_ audit: audit_token_t) -> String? {
        var token = audit
        var buffer = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)
        guard proc_pidpath_audittoken(&token, &buffer, UInt32(buffer.count)) > 0 else { return nil }
        return buffer.withUnsafeBufferPointer { String(cString: $0.baseAddress!) }
    }
}

/// A process as its audit token names it, equal by pid and pid version, the two words that tell processes apart.
struct ProcessToken: Hashable, Sendable {
    let words: [UInt32]

    static func == (one: ProcessToken, other: ProcessToken) -> Bool {
        one.words[5] == other.words[5] && one.words[7] == other.words[7]
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(words[5])
        hasher.combine(words[7])
    }
}
