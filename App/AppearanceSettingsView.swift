import LeashCore
import SwiftUI

/// The text in the menu bar and the dog on every scene. The scene on top follows a change at once, like the open windows.
struct AppearanceSettingsView: View {
    let control: FilterControl
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.controlActiveState) private var activity

    private static let stage = DayStage.Style(
        scale: 0.62, band: 26, icon: 16, sunRise: 99, sunRadius: 25, hills: 56, meter: 33.5)

    var body: some View {
        @Bindable var dog = DogSettings.shared
        VStack(spacing: 0) {
            Color.clear
                .frame(height: 179)
                .modifier(
                    CardSurface(
                        day: control.status.pictureWithData(at: DayClock.fraction(of: control.now, calendar: .leash)),
                        stage: Self.stage, playing: activity != .inactive)
                )
                .accessibilityHidden(true)
                .padding([.horizontal, .top], 20)
            Form {
                Picker(
                    "Show in menu bar",
                    selection: Binding(get: { MenuBarText.current }, set: { MenuBarText.current = $0 })
                ) {
                    ForEach(MenuBarText.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Toggle(isOn: $dog.shows) {
                    Text("Show the dog")
                    Text("Off shows the bar on its own.")
                }
                // Reduce Motion wins without changing what the user chose here.
                Toggle(isOn: reduceMotion ? .constant(false) : $dog.walks) {
                    Text("Let the dog walk")
                    Text("Off when Reduce Motion is on.")
                }
                .disabled(reduceMotion)
            }
            .toggleStyle(.switch)
            .formStyle(.grouped)
            .scrollDisabled(true)
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}
