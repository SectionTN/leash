import LeashCore
import SwiftUI

/// One thing that waits for the user: a new app to allow or block, or an app cut at its own limit.
struct NoticeRow: View {
    let notice: Notice
    let control: FilterControl

    private var wording: Wording { .current }

    var body: some View {
        let presentation = AppPresentation.of(notice.app)
        HStack(spacing: 10) {
            Image(nsImage: presentation.icon).resizable().frame(width: 24, height: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text(notice.title(name: presentation.name, wording: wording))
                    .fontWeight(.semibold).lineLimit(2).truncationMode(.middle)
                Text(notice.detail(wording)).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            HStack(spacing: 6) {
                switch notice {
                case .newApp:
                    Button("Block") { set(.blocked) }.lightPill()
                    Button("Allow") { set(.allowed) }.inkPill()
                case .limitReached:
                    Button(AddDataAmount.title) { addTopUp() }.lightPill()
                }
            }
            .fixedSize()
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(notice.accessibilityLabel(name: presentation.name, wording: wording))
        .accessibilityActions {
            switch notice {
            case .newApp:
                Button("Allow") { set(.allowed) }
                Button("Block") { set(.blocked) }
            case .limitReached:
                Button(AddDataAmount.accessibilityTitle) { addTopUp() }
            }
        }
    }

    private func set(_ state: AppState) {
        Task { await control.setState(state, for: notice.app) }
    }

    private func addTopUp() {
        Task { await control.addTopUp(for: notice.app) }
    }
}
