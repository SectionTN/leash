import LeashCore
import SwiftUI

struct HistoryRanking: View {
    let title: String
    let rows: [RankLine]

    var body: some View {
        if !rows.isEmpty {
            Divider()
            VStack(alignment: .leading, spacing: 10) {
                Text(title).font(.headline).accessibilityAddTraits(.isHeader)
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
                    ForEach(rows) { row in
                        let name = row.title { AppPresentation.of($0).name }
                        GridRow {
                            HStack(spacing: 7) {
                                if case .app(let key) = row.item {
                                    Image(nsImage: AppPresentation.of(key).icon)
                                        .resizable().frame(width: 20, height: 20)
                                }
                                Text(name).lineLimit(1)
                            }
                            .frame(maxWidth: 190, alignment: .leading)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(name)
                            .accessibilityValue(Wording.current.spoken(row.bytes))
                            ProgressView(value: row.fraction)
                                .progressViewStyle(.linear)
                                .frame(minWidth: 70)
                                .accessibilityHidden(true)
                            Text(Wording.current.bytes(row.bytes))
                                .monospacedDigit().fixedSize().gridColumnAlignment(.trailing)
                                .accessibilityHidden(true)
                        }
                    }
                }
            }
        }
    }
}
