import Foundation
import LeashCore
import Security

extension CodeSigning {
    /// The developer on an installed app's certificate, nil for Apple, the App Store, or a signature the sandbox can't read.
    static func developerName(ofAppAt url: URL) -> String? {
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(url as CFURL, [], &code) == errSecSuccess, let code else { return nil }
        var information: CFDictionary?
        let flags = SecCSFlags(rawValue: kSecCSSigningInformation)
        guard SecCodeCopySigningInformation(code, flags, &information) == errSecSuccess,
            let certificates = (information as? [String: Any])?[kSecCodeInfoCertificates as String]
                as? [SecCertificate],
            let leaf = certificates.first, let summary = SecCertificateCopySubjectSummary(leaf) as String?
        else { return nil }
        return DeveloperName.parse(certificateSummary: summary)
    }
}
