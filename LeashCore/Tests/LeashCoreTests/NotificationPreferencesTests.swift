import Testing

@testable import LeashCore

struct NotificationPreferencesTests {
    @Test func setupCanSilenceNotificationsWithoutLosingIndividualChoices() {
        var preferences = NotificationPreferences(saved: [:])
        #expect(preferences.enabled == [.eightyPercent, .usedUp, .newApps, .appLimit, .hotspot, .stopped])
        preferences.set(.newApps, on: false)
        preferences.set(.renewed, on: true)
        preferences.notify = false
        var restored = NotificationPreferences(saved: preferences.saved)
        #expect(restored.enabled.isEmpty)
        restored.notify = true
        #expect(restored.enabled == [.eightyPercent, .usedUp, .appLimit, .renewed, .hotspot, .stopped])
    }

    @Test func enablingOneSwitchAfterOptingOutOnlyEnablesThatAlert() {
        var preferences = NotificationPreferences(saved: [:])
        preferences.notify = false
        preferences.set(.hotspot, on: true)
        #expect(preferences.enabled == [.hotspot])
        preferences.set(.hotspot, on: false)
        #expect(!preferences.notify)
        preferences.notify = true
        #expect(preferences.enabled.contains(.newApps))
        #expect(!preferences.enabled.contains(.renewed))
    }
}
