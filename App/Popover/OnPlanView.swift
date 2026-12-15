import LeashCore
import SwiftUI

/// The popover on a plan, top to bottom: where am I, how much is left, what needs me, who used what, what can I do.
struct OnPlanView: View {
    /// Keeps the whole popover near 700 pt. Past it, the notices and apps scroll.
    private static let listMaxHeight: CGFloat = 440

    let digest: PlanDigest
    let control: FilterControl
    let actions: PopoverActions
    @FocusState private var focused: AppKey?
    @State private var listHeight: CGFloat = 0

    private var wording: Wording { .current }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            PopoverHeader(title: digest.plan.name, subtitle: digest.headerLine(wording)) {
                HStack(spacing: 4) {
                    PauseMenu(control: control) { Image(systemName: "pause.circle") }
                        .menuStyle(.borderlessButton)
                        .menuIndicator(.hidden)
                        .fixedSize()
                        .accessibilityLabel("Pause Leash")
                    MoreMenu(actions: actions)
                }
            }
            GaugeView(digest: digest)
            if digest.countOnly { CountOnlyBox(control: control) }
            if digest.isOver, !digest.countOnly { overBox }
            ScrollViewReader { reader in
                ScrollView {
                    lists.onGeometryChange(for: CGFloat.self, of: \.size.height) { listHeight = $0 }
                }
                .onKeyPress(phases: [.down, .repeat]) { key in navigate(key, reader: reader) }
            }
            .frame(height: min(listHeight, Self.listMaxHeight))
            .scrollBounceBehavior(.basedOnSize)
            if digest.counting == .statistics { statisticsBox }
            Divider()
            PopoverFooter(control: control, actions: actions)
        }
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

    private func appRow(_ line: AppLine) -> some View {
        AppRow(line: line, over: digest.isOver, planName: digest.plan.name, control: control, focus: $focused)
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
            // The count names blocked apps the list leaves out, so the window opens on them.
            Button(digest.moreBlocked > 0 ? "All Apps, \(digest.moreBlocked) More Blocked…" : "All Apps…") {
                actions.openApps(digest.moreBlocked > 0 ? .blocked : .all)
            }
            .buttonStyle(.link)
        }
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
            VStack(alignment: .leading, spacing: 1) {
                Text("macOS")
                Text("What your Mac needs to stay online").font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Text(wording.bytes(digest.systemAndOther)).monospacedDigit().foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "macOS, \(wording.forVoiceOver.bytes(digest.systemAndOther)) today. What your Mac needs to stay online."
        )
    }

    /// The one fixing action when today's allowance is used up.
    private var overBox: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.red)
            VStack(alignment: .leading, spacing: 6) {
                Text("Today's data is used up").bold()
                Text("Apps are stopped until midnight. Always Allowed apps still work.").foregroundStyle(.secondary)
                Button(AddDataAmount.title) { Task { await control.addTopUp() } }.buttonStyle(.borderedProminent)
                    .accessibilityLabel(AddDataAmount.accessibilityTitle)
            }
        }
        .modifier(Boxed())
    }

    private var statisticsBox: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 6) {
                Text("Some usage may be missing").bold()
                Text("Leash can miss short connections while packet counting is off.").foregroundStyle(.secondary)
                Button("Try Again") { Task { await control.retryPacketCounting() } }
                    .accessibilityLabel(SetupCheck.Action.retryCounting.accessibilityLabel)
            }
        }
        .modifier(Boxed())
    }
}
