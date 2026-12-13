import Foundation
import LeashCore
import Observation
import UserNotifications

@MainActor @Observable
final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    private static let stateKey = "notificationState"
    private let control: FilterControl
    let switches: NotificationSwitches
    @ObservationIgnored private var tracker = MomentTracker()
    @ObservationIgnored private var center: UNUserNotificationCenter?
    private(set) var authorization: UNAuthorizationStatus = .notDetermined
    private(set) var asking = false

    var authorized: Bool { authorization == .authorized || authorization == .provisional }

    init(control: FilterControl) {
        self.control = control
        #if DEBUG
            switches = NotificationSwitches(defaults: Demo.isOn ? nil : .standard)
        #else
            switches = NotificationSwitches(defaults: .standard)
        #endif
        super.init()
    }

    func start() {
        let center = UNUserNotificationCenter.current()
        self.center = center
        center.delegate = self
        tracker = MomentTracker(restoring: UserDefaults.standard.data(forKey: Self.stateKey))
        registerCategories()
        Task { await refreshAuthorization() }
    }

    func refreshAuthorization() async {
        guard let center else { return }
        authorization = await center.notificationSettings().authorizationStatus
    }

    @discardableResult
    func requestPermission() async -> Bool {
        guard !asking else { return false }
        #if DEBUG
            if Demo.isOn {
                authorization = .authorized
                return true
            }
        #endif
        guard let center else { return false }
        asking = true
        defer { asking = false }
        await refreshAuthorization()
        if authorization == .notDetermined {
            do {
                _ = try await center.requestAuthorization(options: [.alert, .sound])
            } catch {
                FileHandle.standardError.write(Data("leash: notification permission failed: \(error)\n".utf8))
            }
            await refreshAuthorization()
        }
        return authorized
    }

    func update() {
        let input = MomentInput(
            status: control.status, configuration: control.configuration,
            isExpensive: control.reachable == true && control.snapshot?.isExpensive == true,
            turnedOffByLeash: control.turnedOffByLeash, surfaceVisible: control.surfaceVisible,
            enabled: switches.enabled)
        let before = tracker
        let due = tracker.update(input, now: control.now, calendar: .leash)
        if tracker != before, let data = try? JSONEncoder.leash.encode(tracker) {
            UserDefaults.standard.set(data, forKey: Self.stateKey)
        }
        guard !due.isEmpty else { return }
        Task {
            await refreshAuthorization()
            guard authorized else { return }
            for moment in due where !control.surfaceVisible && switches.isOn(moment.kind) {
                await post(moment)
            }
        }
    }

    private func registerCategories() {
        let amount = withObservationTracking {
            AddDataAmount.current
        } onChange: { [weak self] in
            DispatchQueue.main.async { self?.registerCategories() }
        }
        let categories = MomentCategory.allCases.map { category in
            let actions = category.buttons.map { button in
                UNNotificationAction(
                    identifier: button.rawValue, title: button.title(addAmount: amount, wording: .current),
                    options: button.opensLeash ? [.foreground] : [])
            }
            return UNNotificationCategory(
                identifier: category.rawValue, actions: actions, intentIdentifiers: [], options: [])
        }
        center?.setNotificationCategories(Set(categories))
    }

    private func post(_ moment: Moment) async {
        guard let center else { return }
        let text = moment.text(appName: { AppPresentation.of($0).name }, wording: .current)
        let content = UNMutableNotificationContent()
        content.title = text.title
        content.body = text.body
        content.categoryIdentifier = moment.category.rawValue
        content.threadIdentifier = moment.threadIdentifier
        content.interruptionLevel = .active
        if moment.playsSound { content.sound = .default }
        do {
            content.userInfo = ["target": try JSONEncoder.leash.encode(moment.target)]
            try await center.add(
                UNNotificationRequest(identifier: moment.requestIdentifier, content: content, trigger: nil))
        } catch {
            FileHandle.standardError.write(Data("leash: couldn't post a notification: \(error)\n".utf8))
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        let sound = notification.request.content.sound != nil
        guard await !control.surfaceVisible else { return [] }
        return sound ? [.banner, .list, .sound] : [.banner, .list]
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        let action = response.actionIdentifier
        guard let data = response.notification.request.content.userInfo["target"] as? Data,
            let target = try? JSONDecoder.leash.decode(MomentTarget.self, from: data)
        else { return }
        let button = MomentButton(rawValue: action)
        guard button != nil || action == UNNotificationDefaultActionIdentifier else { return }
        await answer(button, target: target)
    }

    private func answer(_ button: MomentButton?, target: MomentTarget) async {
        let reply = MomentReply.answering(
            button, target: target, configuration: control.configuration, today: CalendarDay(Date(), calendar: .leash))
        switch reply {
        case .setState(let state, let app, let plan):
            await control.setState(state, for: [app], plan: plan)
        case .addData(let plan, let app):
            await control.addTopUp(plan: plan, app: app)
        case .openPopover:
            WindowRequests.shared.pending.append(.popover)
        case .openApps(let plan, let filter):
            WindowRequests.shared.pending.append(.main(MainRoute(plan: plan, filter: filter)))
        case .openAddPlan:
            WindowRequests.shared.pending.append(.main(MainRoute(adding: true)))
        case .nothing: break
        }
    }
}
