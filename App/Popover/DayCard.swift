import LeashCore
import SwiftUI

/// The top of the popover on a plan: what is left today, over the day itself. A pause keeps the card and changes its words.
struct DayCard: View {
    let status: LeashStatus
    /// Today on the plan, or the day from before a pause. Nil for a pause on a network without a plan.
    let digest: PlanDigest?
    let control: FilterControl
    let actions: PopoverActions
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast

    /// The meter and the path with a little air above them. Words that need more lines make the card taller.
    private static let sceneRoom: CGFloat = 159

    private var wording: Wording { .current }

    private var secondary: Color {
        contrast == .increased ? DayColour.ink : DayColour.secondary(status.mood)
    }

    /// The least a card takes, one for each kind of day.
    static func height(for status: LeashStatus) -> CGFloat {
        switch status {
        case .paused: 346
        case .onPlan(let digest) where digest.countOnly: 368
        case .onPlan(let digest) where digest.isOver: 384
        default: 324
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                header
                Spacer(minLength: 8)
                MoreMenu(actions: actions)
            }
            if case .paused(let pause) = status {
                paused(pause).transition(.opacity)
            } else if let digest {
                left(digest).transition(.opacity)
            }
            Spacer(minLength: Self.sceneRoom)
        }
        .padding(.horizontal, 16)
        .padding(.top, 15)
        .frame(maxWidth: .infinity, minHeight: Self.height(for: status), alignment: .top)
        .modifier(
            CardSurface(
                day: status.picture(at: DayClock.fraction(of: control.now, calendar: .leash), before: digest),
                help: allowance)
        )
        .accessibilityElement(children: .contain)
    }

    /// How today's data was worked out. A pause can pass midnight, and then the last day says nothing about today.
    private var allowance: String {
        if case .onPlan(let today) = status { today.helpTag(wording) } else { "" }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(digest?.plan.name ?? "Leash").font(.title3.bold())
            if let digest { Text(digest.headerLine(wording)).font(.callout).foregroundStyle(secondary) }
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    // MARK: A day that counts

    @ViewBuilder
    private func left(_ digest: PlanDigest) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(wording.bytes(digest.left, rounding: .down))
                .font(.system(size: 84, weight: .black, design: .rounded))
                .tracking(-2.9)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .contentTransition(reduceMotion ? .identity : .numericText(value: Double(digest.left)))
                .animation(reduceMotion ? nil : .easeOut(duration: 0.75), value: digest.left)
                // A long figure shrinks onto the line under it, and that line stays in its place.
                .frame(height: 98, alignment: .bottomLeading)
                .padding(.top, -5.5)
            sentences(digest.leftLine(wording))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            [digest.gaugeAccessibility(wording), digest.note].compactMap(\.self).joined(separator: " ")
        )
        .help(digest.helpTag(wording))
        if digest.countOnly {
            Button {
                Task { await control.pause(nil) }
            } label: {
                PillTitle(title: "Block Again")
            }
            .modifier(CardButton())
        } else if digest.isOver {
            Button {
                Task { await control.addTopUp() }
            } label: {
                PillTitle(title: AddDataAmount.title)
            }
            .accessibilityLabel(AddDataAmount.accessibilityTitle)
            .modifier(CardButton())
        }
    }

    // MARK: A pause

    @ViewBuilder
    private func paused(_ pause: Pause) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(wording.pauseTitle(pause))
                .font(.system(size: 38, weight: .black, design: .rounded))
                .tracking(-1.3)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.top, 3)
            sentences("Leash isn't counting or blocking. Your carrier still is.")
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(beforePause(wording.forVoiceOver) ?? "")
        .help(beforePause(wording) ?? "")
        HStack(spacing: 8) {
            Button {
                Task { await control.pause(nil) }
            } label: {
                PillTitle(title: "Resume Now")
            }
            .inkPill()
            .keyboardShortcut(.defaultAction)
            if pause.until != nil {
                PauseMenu(control: control) {
                    Text("Pause Longer…").fontWeight(.semibold).padding(.horizontal, 15).frame(minHeight: 32)
                        .onCard(in: .capsule)
                }
                .labelMenu()
            }
        }
        .controlSize(.large)
        .padding(.top, 13)
    }

    /// The path shows the day from before the pause, and this says it.
    private func beforePause(_ wording: Wording) -> String? {
        digest.map { "Before the pause: \($0.usedLine(wording))\(control.snapshotIsToday ? " today" : "")." }
    }

    /// One line when it fits, else a line for each sentence.
    private func sentences(_ text: String) -> some View {
        ViewThatFits(in: .horizontal) {
            Text(text)
            Text(text.replacing(". ", with: ".\n")).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
        }
        .font(.system(size: 14, weight: .semibold))
        .foregroundStyle(secondary)
        .monospacedDigit()
    }
}

/// The one button on a card that fixes its state.
private struct CardButton: ViewModifier {
    func body(content: Content) -> some View {
        content.inkPill().controlSize(.large).padding(.top, 13)
    }
}
