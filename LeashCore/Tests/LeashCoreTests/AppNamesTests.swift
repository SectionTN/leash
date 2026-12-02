import Foundation
import Testing

@testable import LeashCore

struct AppNamesTests {
    @Test func basicsReadPlainly() {
        #expect(
            AppleBasics.plainName(.signed(team: "apple", identifier: "com.apple.mDNSResponder"))
                == "Website lookups (mDNSResponder)")
        #expect(
            AppleBasics.plainName(.signed(team: "apple", identifier: "com.apple.trustd"))
                == "Certificate checks (trustd)")
        #expect(
            AppleBasics.plainName(.signed(team: "apple", identifier: "com.apple.apsd")) == "Push notifications (apsd)")
        #expect(AppleBasics.plainName(.signed(team: "apple", identifier: "com.apple.timed")) == "Clock (timed)")
        #expect(AppleBasics.plainName(.other) == "Other data")
        #expect(AppleBasics.plainName(.identifier("com.apple.mDNSResponder")) == nil)
        #expect(AppleBasics.plainName(.named("node")) == nil)
    }

    @Test func developerIDCertificatesName() {
        #expect(
            DeveloperName.parse(certificateSummary: "Developer ID Application: Tinyspeck, Inc. (BQR82RBBHL)")
                == "Tinyspeck, Inc.")
        #expect(
            DeveloperName.parse(certificateSummary: "Developer ID Application: The Browser Company (S6N5ZBQ2X4)")
                == "The Browser Company")
        #expect(DeveloperName.parse(certificateSummary: "Apple Mac OS Application Signing") == nil)
        #expect(DeveloperName.parse(certificateSummary: "Software Signing") == nil)
        #expect(DeveloperName.parse(certificateSummary: "Developer ID Application: (ABC)") == nil)
    }
}
