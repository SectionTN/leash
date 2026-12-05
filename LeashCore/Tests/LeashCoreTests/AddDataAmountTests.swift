import Foundation
import Testing

@testable import LeashCore

struct AddDataAmountTests {
    let w = Wording(locale: Locale(identifier: "en_GB"), timeZone: TimeZone(identifier: "UTC")!)

    @Test func settingsOffersFourAmounts() {
        #expect(AddDataAmount.choices.map { w.bytes($0) } == ["100 MB", "200 MB", "500 MB", "1 GB"])
        #expect(AddDataAmount.standard == 200 * .megabyte)
    }

    @Test func aSavedAmountThatIsNoChoiceReadsAsTheStandard() {
        #expect(AddDataAmount.amount(saved: 500_000_000) == 500 * .megabyte)
        #expect(AddDataAmount.amount(saved: 0) == 200 * .megabyte)
        #expect(AddDataAmount.amount(saved: 300_000_000) == 200 * .megabyte)
    }

    @Test func buttonsNameTheAmount() {
        #expect(AddDataAmount.buttonTitle(.gigabyte, wording: w) == "Add 1 GB")
        #expect(AddDataAmount.buttonTitle(100 * .megabyte, wording: w) == "Add 100 MB")
    }
}
