import LeashCore
import SwiftUI

/// The popover on a plan, top to bottom: where am I, how much is left, what needs me, who used what, what can I do.
struct OnPlanView: View {
    /// Keeps the whole popover near 700 pt. Past it, the notices and apps scroll.
    private static let listMaxHeight: CGFloat = 440

    let digest: PlanDigest
    let control: FilterControl
    let actions: PopoverActions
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
            ScrollView {
                lists.onGeometryChange(for: CGFloat.self, of: \.size.height) { listHeight = $0 }
            }
            .frame(height: min(listHeight, Self.listMaxHeight))
            .scrollBounceBehavior(.basedOnSize)
            if digest.counting == .statistics { statisticsBox }
            Divider()
            PopoverFooter(digest: digest, control: control, actions: actions)
        }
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
                    heading("Apps today")
                    Spacer()
                    Text(wording.bytes(digest.used)).font(.caption).foregroundStyle(.secondary).monospacedDigit()
                }
                ForEach(digest.apps) { line in
                    AppRow(line: line, over: digest.isOver, planName: digest.plan.name, control: control)
                }
                systemRow
            }
            if !digest.blocked.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    heading("Blocked today")
                    ForEach(digest.blocked) { line in
                        AppRow(line: line, over: digest.isOver, planName: digest.plan.name, control: control)
                    }
                }
            }
            Button(
                digest.moreBlocked > 0 ? "All Apps, \(digest.moreBlocked) More Blocked…" : "All Apps…",
                action: actions.openMain
            )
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
                Text("System and other")
                Text("DNS, certificates, push, time, unclaimed bytes").font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Text(wording.bytes(digest.systemAndOther)).monospacedDigit().foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "System and other, \(wording.forVoiceOver.bytes(digest.systemAndOther)) today. DNS, certificates, push, time, unclaimed bytes."
        )
    }

    /// The one fixing action when today's allowance is used up.
    private var overBox: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.red)
            VStack(alignment: .leading, spacing: 6) {
                Text("Today's allowance is used up").bold()
                Text("Apps are cut until midnight. Essential apps still work.").foregroundStyle(.secondary)
                Button("Add 200 MB") { Task { await control.addTopUp() } }.buttonStyle(.borderedProminent)
            }
        }
        .modifier(Boxed())
    }

    private var statisticsBox: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 6) {
                Text("Estimating from flow statistics").bold()
                Text("Packet counting didn't start, so totals may run a little low.").foregroundStyle(.secondary)
                Button("Try Again") { Task { await control.retryPacketCounting() } }
            }
        }
        .modifier(Boxed())
    }
}
