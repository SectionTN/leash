import LeashCore
import SwiftUI

/// Today's data in a row of the list: a large number and a small unit.
struct RowFigure: View {
    let bytes: Bytes

    var body: some View {
        let figure = ByteText.figure(bytes)
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(figure.number).font(.system(size: 14, weight: .heavy, design: .rounded)).monospacedDigit()
            Text(figure.unit).font(.callout).foregroundStyle(.secondary)
        }
        .fixedSize()
    }
}
