import LeashCore
import SwiftUI

/// The apps that used the most, three in a row, with what the others used and any note about the figures.
struct HistoryRanking: View {
    let title: String
    let ranking: Ranking
    let notes: [Note]

    struct Note: Identifiable {
        let text: String
        var spoken: String?
        var id: String { text }
    }

    var body: some View {
        if !ranking.rows.isEmpty || !notes.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline, spacing: 16) {
                    if !ranking.rows.isEmpty {
                        Text(title).font(.system(size: 14, weight: .bold)).fixedSize()
                            .accessibilityAddTraits(.isHeader)
                    }
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 4) {
                            ForEach(notes) { note in
                                if note.id != notes.first?.id { Text("·").accessibilityHidden(true) }
                                words(of: note)
                            }
                        }
                        VStack(alignment: .trailing, spacing: 2) {
                            ForEach(notes) { words(of: $0) }
                        }
                        .multilineTextAlignment(.trailing)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    .font(.system(size: 12)).monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 30), count: 3), spacing: 20) {
                    ForEach(ranking.rows) { RankCell(row: $0) }
                }
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 15)
        }
    }

    private func words(of note: Note) -> some View {
        Text(note.text).accessibilityLabel(note.spoken ?? note.text)
    }
}

private struct RankCell: View {
    let row: RankLine

    private var icon: NSImage {
        switch row.item {
        case .app(let key): AppPresentation.of(key).icon
        case .macOS: AppPresentation.of(.other).icon
        }
    }

    var body: some View {
        let name = row.title { AppPresentation.of($0).name }
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                // The images macOS gives have an empty margin of about a tenth on each side.
                Image(nsImage: icon).resizable().frame(width: 42, height: 42).padding(-4)
                VStack(alignment: .leading, spacing: 1) {
                    Text(Wording.current.bytes(row.bytes))
                        .font(.system(size: 20, weight: .black, design: .rounded)).tracking(-0.6).monospacedDigit()
                        .minimumScaleFactor(0.7)
                    Text(name).font(.system(size: 12)).foregroundStyle(.secondary)
                }
                .lineLimit(1)
            }
            ProgressView(value: row.fraction).progressViewStyle(.linear).controlSize(.small)
                .tint(DayColour.field(.room))
                .frame(height: 5)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityValue(Wording.current.spoken(row.bytes))
    }
}
