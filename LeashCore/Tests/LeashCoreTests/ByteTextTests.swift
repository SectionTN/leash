import Foundation
import Testing

@testable import LeashCore

struct ByteTextTests {
    let us = Locale(identifier: "en_US")

    @Test func wholeMegabytesBelowAGigabyte() {
        #expect(ByteText.short(600_400_000, locale: us) == "600 MB")
        #expect(ByteText.short(0, locale: us) == "0 MB")
        #expect(ByteText.short(999_400_000, locale: us) == "999 MB")
    }

    @Test func roundingToAThousandMegabytesSwitchesToGigabytes() {
        #expect(ByteText.short(999_600_000, locale: us) == "1 GB")
    }

    @Test func oneDecimalForGigabytesUnlessItIsZero() {
        #expect(ByteText.short(1_000_000_000, locale: us) == "1 GB")
        #expect(ByteText.short(1_040_000_000, locale: us) == "1 GB")
        #expect(ByteText.short(1_200_000_000, locale: us) == "1.2 GB")
        #expect(ByteText.short(17_600_000_000, locale: us) == "17.6 GB")
        #expect(ByteText.short(1_234_500_000_000, locale: us) == "1,234.5 GB")
    }

    @Test func leftFiguresRoundDown() {
        #expect(ByteText.short(399_900_000, rounding: .down, locale: us) == "399 MB")
        #expect(ByteText.short(1_290_000_000, rounding: .down, locale: us) == "1.2 GB")
        #expect(ByteText.short(999_999_999, rounding: .down, locale: us) == "999 MB")
    }

    @Test func aNegativeCountReadsZero() {
        #expect(ByteText.short(-5, locale: us) == "0 MB")
    }

    @Test func theDecimalMarkFollowsTheLocale() {
        #expect(ByteText.short(1_200_000_000, locale: Locale(identifier: "fr_FR")) == "1,2 GB")
    }

    @Test func spokenUnitsAreWords() {
        #expect(ByteText.spoken(400_000_000, locale: us) == "400 megabytes")
        #expect(ByteText.spoken(1_000_000, locale: us) == "1 megabyte")
        #expect(ByteText.spoken(1_000_000_000, locale: us) == "1 gigabyte")
        #expect(ByteText.spoken(1_200_000_000, locale: us) == "1.2 gigabytes")
    }

    @Test(
        arguments: [(0, "0", "MB"), (254, "254", "MB"), (999, "999", "MB"), (1_000, "1", "GB"), (1_340, "1.3", "GB")]
            as [(Bytes, String, String)])
    func aFigureSplitsIntoItsNumberAndUnit(megabytes: Bytes, number: String, unit: String) {
        let english = Locale(identifier: "en_US")
        let figure = ByteText.figure(megabytes * .megabyte, locale: english)
        #expect(figure.number == number)
        #expect(figure.unit == unit)
        #expect(ByteText.short(megabytes * .megabyte, locale: english) == "\(number) \(unit)")
    }
}
