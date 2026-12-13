import LeashCore
import SwiftUI

/// The data for one selection, independent of the network that supplies today's numbers.
struct PeriodReading {
    let source: PeriodSource
    let state: PeriodLoader.State
    let retry: () -> Void

    var saved: SavedPeriod? {
        guard case .loaded(let period) = state else { return nil }
        return period
    }

    var canCorrect: Bool { source == .live || saved != nil }

    var note: String? {
        switch source {
        case .live: nil
        case .offline: "Usage is unavailable until Leash responds."
        case .unsupported: "To see this period's usage, reinstall Leash in Settings > Setup."
        case .saving: "Leash is saving the last few seconds of usage."
        case .storageFailed: "Leash couldn't save usage. Check the available disk space."
        case .history:
            switch state {
            case .loading: "Loading this period's usage…"
            case .failed: "Leash couldn't read this period's usage."
            case .loaded: nil
            }
        }
    }
}

struct PeriodReader<Content: View>: View {
    let control: FilterControl
    let plan: Plan
    @ViewBuilder let content: (PeriodReading) -> Content
    @State private var loader = PeriodLoader()
    @State private var retry = 0

    private struct Request: Equatable {
        let source: PeriodSource
        let retry: Int
    }

    var body: some View {
        let source = control.periodSource(for: plan, at: control.now)
        let reading = PeriodReading(source: source, state: loader.state(for: source), retry: { retry += 1 })
        content(reading)
            .task(id: Request(source: source, retry: retry)) {
                await loader.load(source) { await control.history($0) }
            }
    }
}
