import LeashCore
import SwiftUI

/// What needs the user, the apps that used data today and the blocked ones that tried.
struct PlanList: View {
    /// Past this the list scrolls, and sooner on a small screen.
    private static let tallest: CGFloat = 440
    private static let shortest: CGFloat = 80

    let digest: PlanDigest
    let control: FilterControl
    let actions: PopoverActions
    /// The height the screen leaves between the card and the footer.
    let room: CGFloat
    /// A pause folds the list away.
    let isFolded: Bool
    @FocusState private var focused: AppKey?
    /// Nil until the first layout, which shows the list as it is.
    @State private var height: CGFloat?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var wording: Wording { .current }

    private var motion: Animation? { reduceMotion ? nil : PopoverView.resizing }
    private var limit: CGFloat { min(Self.tallest, max(room, Self.shortest)) }

    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                lists.onGeometryChange(for: CGFloat.self, of: \.size.height) { new in
                    withAnimation(height == nil ? nil : motion) { height = new }
                }
            }
            .onKeyPress(phases: [.down, .repeat]) { key in navigate(key, reader: reader) }
        }
        .scrollBounceBehavior(.basedOnSize)
        // A list that grows into place would show a scroll bar on the way.
        .scrollIndicators((height ?? 0) > limit ? .automatic : .never)
        .frame(height: isFolded ? 0 : height.map { min($0, limit) }, alignment: .top)
        .opacity(isFolded ? 0 : 1)
        .disabled(isFolded)
        .accessibilityHidden(isFolded)
    }

    private func navigate(_ key: KeyPress, reader: ScrollViewProxy) -> KeyPress.Result {
        guard let focused, key.modifiers.intersection([.command, .control, .option]).isEmpty else {
            return .ignored
        }
        let move: AppNavigation
        switch key.key {
        case .upArrow: move = .previous
        case .downArrow: move = .next
        default:
            guard let letter = key.characters.first, letter.isLetter else { return .ignored }
            move = .letter(letter)
        }
        let rows = (digest.apps + digest.blocked).map(\.app)
        guard let app = move.target(in: rows, after: focused, name: { AppPresentation.of($0).name }) else {
            return .ignored
        }
        self.focused = app
        reader.scrollTo(app)
        return .handled
    }

    /// The card or a notice already says why the app stopped, so its row doesn't say it again.
    private func appRow(_ line: AppLine) -> some View {
        let said = line.cut == .allowance || digest.notices.contains { $0.app == line.app }
        return AppRow(
            line: line, over: digest.isOver, showsStatus: !said, planName: digest.plan.name, control: control,
            focus: $focused
        )
        .id(line.app)
    }

    private var lists: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !digest.notices.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    heading("Needs you")
                    ForEach(digest.notices) { NoticeRow(notice: $0, control: control) }
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    heading("Using data today")
                    Spacer()
                    Text(wording.bytes(digest.used)).font(.caption).foregroundStyle(.secondary).monospacedDigit()
                        .accessibilityLabel(wording.forVoiceOver.bytes(digest.used))
                }
                if let note = digest.newAppsLine {
                    Text(note).font(.callout).foregroundStyle(.secondary)
                }
                ForEach(digest.apps) { appRow($0) }
                systemRow
            }
            if !digest.blocked.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    heading("Blocked today")
                    ForEach(digest.blocked) { appRow($0) }
                }
            }
            // Open Leash already opens the window, so the link shows only to name the blocked apps the list leaves out.
            if digest.moreBlocked > 0 {
                Button("All Apps, \(digest.moreBlocked) More Blocked...") { actions.openApps(.blocked) }
                    .buttonStyle(.link)
            }
        }
        .padding(.top, 16)
        .padding(.bottom, 14)
        .padding(.horizontal, PopoverView.inset)
    }

    private func heading(_ title: String) -> some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .textCase(.uppercase)
            .foregroundStyle(.secondary)
            .accessibilityAddTraits(.isHeader)
    }

    private var systemRow: some View {
        HStack(spacing: 10) {
            Image(nsImage: NSImage(named: NSImage.computerName) ?? NSImage()).resizable().frame(width: 24, height: 24)
            Text("macOS")
            Spacer(minLength: 8)
            Text(wording.bytes(digest.systemAndOther)).monospacedDigit().foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "macOS, \(wording.forVoiceOver.bytes(digest.systemAndOther)) today. What your Mac needs to stay online."
        )
    }
}
