import Foundation
import Testing

@testable import LeashCore

struct LimitTextTests {
    let us = Locale(identifier: "en_US")
    let german = Locale(identifier: "de_DE")

    @Test func emptyTextMeansNoLimit() {
        #expect(LimitText.parse("", locale: us) == .noLimit)
        #expect(LimitText.parse("   ", locale: us) == .noLimit)
    }

    @Test func wholeMegabytesAreALimit() {
        #expect(LimitText.parse("200", locale: us) == .limit(200 * .megabyte))
        #expect(LimitText.parse(" 50 ", locale: us) == .limit(50 * .megabyte))
    }

    @Test func figuresAreReadTheWayTheLocaleWritesThem() {
        #expect(LimitText.parse("1,500", locale: us) == .limit(1_500 * .megabyte))
        #expect(LimitText.parse("1.500", locale: german) == .limit(1_500 * .megabyte))
    }

    @Test func theRangeIsOneToTenMillionMegabytes() {
        #expect(LimitText.parse("1", locale: us) == .limit(.megabyte))
        #expect(LimitText.parse("10000000", locale: us) == .limit(10_000_000 * .megabyte))
        #expect(LimitText.parse("0", locale: us) == nil)
        #expect(LimitText.parse("10000001", locale: us) == nil)
        #expect(LimitText.parse("-5", locale: us) == nil)
    }

    @Test func textThatIsNotAWholeFigureIsNotALimit() {
        #expect(LimitText.parse("abc", locale: us) == nil)
        #expect(LimitText.parse("12.5", locale: us) == nil)
        #expect(LimitText.parse("12,5", locale: german) == nil)
    }

    @Test func aLimitIsWrittenInWholeMegabytes() {
        #expect(LimitText.text(200 * .megabyte, locale: us) == "200")
        #expect(LimitText.text(1_500 * .megabyte, locale: us) == "1,500")
        #expect(LimitText.text(1_500 * .megabyte, locale: german) == "1.500")
        #expect(LimitText.text(nil, locale: us) == "")
    }

    @Test func whatIsWrittenReadsBackAsTheSameLimit() {
        for locale in [us, german, Locale(identifier: "fr_FR")] {
            let text = LimitText.text(1_234_567 * .megabyte, locale: locale)
            #expect(LimitText.parse(text, locale: locale) == .limit(1_234_567 * .megabyte))
        }
    }
}
