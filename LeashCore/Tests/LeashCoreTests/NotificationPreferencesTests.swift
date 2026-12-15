import Testing

@testable import LeashCore

struct NotificationPreferencesTests {
    @Test func anExplicitSetupChoiceSurvivesAChangeOfPermission() {
        let allowed = SetupNotifications.allowed(enabled: true)
        let denied = SetupNotifications.denied
        #expect(!SetupNotifications.undecided.selection(false, firstSetup: true))
        #expect(!denied.selection(false, firstSetup: true))
        #expect(!allowed.selection(false, firstSetup: true))
        #expect(!denied.selection(true, firstSetup: false))
        #expect(SetupNotifications.allowed(enabled: false).selection(true, firstSetup: false))
    }

    @Test func setupFollowsTheSavedChoicesUntilTheUserChangesTheSwitch() {
        #expect(SetupNotifications.undecided.selection(nil, firstSetup: true))
        #expect(!SetupNotifications.undecided.selection(nil, firstSetup: false))
        #expect(!SetupNotifications.denied.selection(nil, firstSetup: true))
        #expect(!SetupNotifications.allowed(enabled: false).selection(nil, firstSetup: true))
        #expect(SetupNotifications.allowed(enabled: true).selection(nil, firstSetup: false))
    }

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
