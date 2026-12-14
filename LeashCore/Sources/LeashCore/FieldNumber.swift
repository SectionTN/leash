import Foundation
import RegexBuilder

/// The whole field must be a number, so a French decimal typed as "17.6" cannot turn into 17.
func numberInField(_ text: String, locale: Locale) -> Double? {
    let figure = Regex { Capture { .localizedDouble(locale: locale) } }
    return text.trimmingCharacters(in: .whitespaces).wholeMatch(of: figure)?.1
}
