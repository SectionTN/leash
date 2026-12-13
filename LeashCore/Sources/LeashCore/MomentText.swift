import Foundation

/// A notification's words.
public struct MomentText: Equatable, Sendable {
    public var title: String
    public var body: String

    public init(title: String, body: String) {
        self.title = title
        self.body = body
    }
}

/// A notification button. The raw value is its action identifier.
public enum MomentButton: String, CaseIterable, Sendable {
    case allow, keepBlocked, addData, openLeash, review, addPlan, noPlan

    /// `addAmount` is the Add Data amount from Settings.
    public func title(addAmount: Bytes, wording: Wording) -> String {
        switch self {
        case .allow: "Allow"
        case .keepBlocked: "Keep Blocked"
        case .addData: wording.addData(addAmount)
        case .openLeash: "Open Leash"
        case .review: "Review"
        case .addPlan: "Add Data Plan…"
        case .noPlan: "No Data Plan"
        }
    }

    /// The button brings Leash forward, so its action needs the app in front.
    public var opensLeash: Bool {
        switch self {
        case .openLeash, .review, .addPlan: true
        case .allow, .keepBlocked, .addData, .noPlan: false
        }
    }
}

/// A set of buttons, registered once. The raw value is its category identifier.
public enum MomentCategory: String, CaseIterable, Sendable {
    case usedUp, newApp, newApps, appLimit, hotspot, stopped, plain

    /// Two at most, since macOS shows two.
    public var buttons: [MomentButton] {
        switch self {
        case .usedUp: [.addData, .openLeash]
        case .newApp: [.allow, .keepBlocked]
        case .newApps: [.review]
        case .appLimit: [.addData]
        case .hotspot: [.addPlan, .noPlan]
        case .stopped: [.openLeash]
        case .plain: []
        }
    }
}

extension Moment {
    /// `appName` gives the name the user sees for an app.
    public func text(appName: (AppKey) -> String, wording: Wording) -> MomentText {
        switch self {
        case .eightyPercent(_, let planName, let left, _):
            MomentText(
                title: "80% of today's data is used",
                body: "\(wording.bytes(left, rounding: .down)) left today on \(planName).")
        case .usedUp(_, let planName, _):
            MomentText(
                title: "Today's data is used up",
                body: "Apps on \(planName) are stopped until midnight. Always Allowed apps still work.")
        case .newApp(_, let planName, let app):
            MomentText(title: "\(appName(app)) is blocked", body: "It's new on \(planName). Allow it to use data?")
        case .newApps(_, let planName, let apps):
            MomentText(
                title: "\(apps.count) new apps blocked",
                body: "\(wording.appList(apps, appName: appName)) tried to use data on \(planName).")
        case .appLimit(_, let app, let limit, _):
            MomentText(
                title: "\(appName(app)) used its \(wording.bytes(limit)) for today",
                body: "It's stopped until midnight.")
        case .renewed(_, let planName, let left, let days, let perDay):
            MomentText(
                title: "\(planName) renewed",
                body: "\(wording.bytes(left, rounding: .down)) for the next \(wording.dayCount(days)). "
                    + "About \(wording.bytes(perDay, rounding: .down)) a day.")
        case .hotspot:
            MomentText(title: "This looks like a hotspot", body: "Add its data plan so Leash can keep it in check.")
        case .stopped(.off):
            MomentText(title: "Leash is off", body: "macOS turned Leash off. Open Leash to turn it back on.")
        case .stopped(.notResponding):
            MomentText(
                title: "Leash stopped responding",
                body: "Blocking may still be on. Open Leash to try again or turn it off.")
        }
    }

    public var category: MomentCategory {
        switch self {
        case .eightyPercent, .renewed: .plain
        case .usedUp: .usedUp
        case .newApp: .newApp
        case .newApps: .newApps
        case .appLimit: .appLimit
        case .hotspot: .hotspot
        case .stopped: .stopped
        }
    }

    /// One stack per plan, and one for Leash itself.
    public var threadIdentifier: String {
        plan?.uuidString ?? "leash"
    }

    /// The same moment gets the same identifier, so a later one replaces it. Today's data has one per plan and day.
    public var requestIdentifier: String {
        switch self {
        case .eightyPercent(let plan, _, _, let day), .usedUp(let plan, _, let day):
            "today.\(plan.uuidString).\(day.token)"
        case .newApp(let plan, _, let app):
            "newApp.\(plan.uuidString).\(app.token)"
        case .newApps(let plan, _, let apps):
            "newApps.\(plan.uuidString).\(apps.map(\.token).joined(separator: ","))"
        case .appLimit(let plan, let app, _, let day):
            "appLimit.\(plan.uuidString).\(app.token).\(day.token)"
        case .renewed(let plan, _, _, _, _):
            "renewed.\(plan.uuidString)"
        case .hotspot(let network):
            "hotspot.\(network.interfaceType.rawValue).\(network.gatewayMAC)"
        case .stopped:
            "stopped"
        }
    }

    /// Only a day that ran out makes a sound.
    public var playsSound: Bool {
        if case .usedUp = self { true } else { false }
    }
}

extension MomentKind {
    /// The switch in the Notifications tab.
    public var settingTitle: String {
        switch self {
        case .eightyPercent: "Today's data is 80% used"
        case .usedUp: "Today's data is used up"
        case .newApps: "A new app is blocked"
        case .appLimit: "An app reaches its own limit"
        case .renewed: "A data plan renews"
        case .hotspot: "I join a hotspot with no data plan"
        case .stopped: "Leash turns off or stops responding"
        }
    }

    /// The line under a switch, for the ones that need it.
    public var settingNote: String? {
        switch self {
        case .newApps: "At most one every 10 minutes."
        case .hotspot: "Once per network."
        case .eightyPercent, .usedUp, .appLimit, .renewed, .stopped: nil
        }
    }
}

extension Wording {
    /// "Figma, Linear, Notion and 2 more": three names in name order, then a count, in one list of this Mac's style.
    func appList(_ apps: [AppKey], appName: (AppKey) -> String) -> String {
        let named = apps.map { (app: $0, name: appName($0)) }.sorted {
            switch $0.name.localizedStandardCompare($1.name) {
            case .orderedAscending: true
            case .orderedDescending: false
            case .orderedSame: String(describing: $0.app) < String(describing: $1.app)
            }
        }
        let shown = named.prefix(3).map(\.name)
        let rest = named.count - shown.count
        return (shown + (rest > 0 ? ["\(rest) more"] : [])).formatted(.list(type: .and).locale(locale))
    }
}

extension CalendarDay {
    /// "2026-12-1", for identifiers.
    fileprivate var token: String { "\(year)-\(month)-\(day)" }
}

extension AppKey {
    /// A short text that names the key, for identifiers.
    fileprivate var token: String {
        switch self {
        case .signed(let team, let identifier): "\(team):\(identifier)"
        case .identifier(let identifier): "id:\(identifier)"
        case .named(let name): "name:\(name)"
        case .simulator: "simulator"
        case .other: "other"
        }
    }
}
