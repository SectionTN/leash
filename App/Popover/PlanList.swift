import LeashCore
import SwiftUI

/// What needs the user, the apps that used data today and the blocked ones that tried.
struct PlanList: View {
    /// Past this the list scrolls, and sooner on a small screen.
    private static let tallest: CGFloat = 470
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
    private func appRow(_ line: AppLine, menuWidth: CGFloat) -> some View {
        let said = line.cut == .allowance || digest.notices.contains { $0.app == line.app }
        return AppRow(
            line: line, over: digest.isOver, showsStatus: !said, menuWidth: menuWidth, planName: digest.plan.name,
            control: control, focus: $focused
        )
        .id(line.app)
        // A new row lands from a little above its place.
        .transition(.opacity.combined(with: .offset(y: -8)))
    }

    private func menuWidth(for lines: [AppLine]) -> CGFloat {
        StateMenu.compactWidth(marked: lines.contains { $0.rule?.state != .allowed })
    }

    private var lists: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !digest.notices.isEmpty { notices }
            using
            if !digest.blocked.isEmpty { blocked }
            // Open Leash already opens the window, so the link shows only to name the blocked apps the list leaves out.
            if digest.moreBlocked > 0 {
                Button("All Apps, \(digest.moreBlocked) More Blocked…") { actions.openApps(.blocked) }
                    .buttonStyle(.link)
                    .padding(.horizontal, PopoverView.inset)
            }
        }
        .padding(.top, 16)
        .padding(.bottom, 14)
        .animation(motion, value: digest.notices.map(\.app) + (digest.apps + digest.blocked).map(\.app))
    }

    /// The only box, since only these wait for an answer.
    private var notices: some View {
        VStack(alignment: .leading, spacing: 0) {
            // The box needs no title to read, and VoiceOver still finds it by its heading.
            Color.clear.frame(height: 1)
                .accessibilityElement()
                .accessibilityLabel("Needs you")
                .accessibilityAddTraits(.isHeader)
            ForEach(digest.notices) { notice in
                if notice.id != digest.notices.first?.id { Divider() }
                NoticeRow(notice: notice, control: control)
            }
        }
        .modifier(Boxed(vertical: 2))
        .accessibilityElement(children: .contain)
        .padding(.horizontal, PopoverView.boxInset)
        .transition(.opacity)
    }

    private var using: some View {
        let menuWidth = menuWidth(for: digest.apps)
        return VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline) {
                heading("Using data today")
                Spacer()
                Text(wording.bytes(digest.used)).font(.callout).foregroundStyle(.secondary).monospacedDigit()
                    .accessibilityLabel(wording.forVoiceOver.bytes(digest.used))
            }
            if let note = digest.newAppsLine {
                Text(note).font(.callout).foregroundStyle(.secondary)
            }
            VStack(spacing: 0) {
                ForEach(digest.apps) { line in
                    appRow(line, menuWidth: menuWidth).overlay(alignment: .bottom) { Divider() }
                }
                systemRow(menuWidth: menuWidth)
            }
        }
        .padding(.horizontal, PopoverView.inset)
    }

    private var blocked: some View {
        VStack(alignment: .leading, spacing: 2) {
            heading("Blocked today")
            VStack(spacing: 0) {
                ForEach(digest.blocked) { line in
                    appRow(line, menuWidth: menuWidth(for: digest.blocked))
                        .overlay(alignment: .bottom) { if line.id != digest.blocked.last?.id { Divider() } }
                }
            }
        }
        .padding(.horizontal, PopoverView.inset)
        .transition(.opacity)
    }

    private func heading(_ title: String) -> some View {
        Text(title)
            .font(.callout.weight(.semibold))
            .foregroundStyle(.secondary)
            .accessibilityAddTraits(.isHeader)
    }

    private func systemRow(menuWidth: CGFloat) -> some View {
        HStack(spacing: 10) {
            Image(nsImage: NSImage(named: NSImage.computerName) ?? NSImage()).resizable().frame(width: 24, height: 24)
            Text("macOS").fontWeight(.medium)
            Spacer(minLength: 8)
            RowFigure(bytes: digest.systemAndOther).padding(.trailing, menuWidth + 10 - AppRow.menuOverhang)
        }
        .frame(minHeight: AppRow.height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "macOS, \(wording.forVoiceOver.bytes(digest.systemAndOther)) today. What your Mac needs to stay online."
        )
    }
}
