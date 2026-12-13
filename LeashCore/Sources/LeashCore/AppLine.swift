import Foundation

/// One app in the popover's list, with what the row needs to say about it.
public struct AppLine: Equatable, Sendable, Identifiable {
    public var app: AppKey
    public var today: Bytes
    /// The effective rule on the plan. Nil is a new app.
    public var rule: AppRule?
    /// The app's own limit today, its top-ups included, as the engine cuts at it.
    public var limit: Bytes?
    public var cut: DropReason?
    /// The last attempt today, if any.
    public var triedAt: Date?

    public var id: AppKey { app }

    public init(app: AppKey, today: Bytes, rule: AppRule?, limit: Bytes?, cut: DropReason?, triedAt: Date?) {
        self.app = app
        self.today = today
        self.rule = rule
        self.limit = limit
        self.cut = cut
        self.triedAt = triedAt
    }

    /// "Xcode, 200 megabytes today, allowed. Stopped: used its 200 megabytes today."
    public func accessibilityLabel(name: String, over: Bool, wording: Wording) -> String {
        let voice = wording.forVoiceOver
        let head = "\(name), \(voice.bytes(today)) today, \((rule?.state.title ?? "New").lowercased())"
        return voice.sentences([head] + [note(over: over, wording: voice)].compactMap { $0 })
    }

    /// "Xcode, allowed.", the row on a plan the Mac isn't on, where nothing is counted today.
    public func ruleAccessibilityLabel(name: String) -> String {
        "\(name), \((rule?.state.title ?? "New").lowercased())."
    }

    /// "Xcode, Allowed. Change state", what VoiceOver reads for the row's state button.
    public func stateAccessibilityLabel(name: String) -> String {
        "\(name), \(rule?.state.title ?? "New"). Change state"
    }

    /// The row's second line: what happened to the app today, or what kind of app it is.
    public func note(over: Bool, wording: Wording) -> String? {
        if let status = status(over: over, wording: wording) { return status }
        // A blocked app that didn't try has nothing to say.
        if rule?.state == .blocked { return nil }
        switch app {
        case .named, .identifier: return "Runs without a window"
        case .signed, .simulator, .other: return nil
        }
    }

    /// Why the app is stopped, when a blocked app tried, or that an Always Allowed app still works. Nil on a quiet day.
    public func status(over: Bool, wording: Wording, compact: Bool = false) -> String? {
        let time = triedAt.map(wording.time)
        let tried = time.map { " · tried at \($0)" } ?? ""
        switch cut {
        case .unknown:
            if compact { return time.map { "Blocked at \($0)" } ?? "New app blocked" }
            return "Blocked: new app" + tried
        case .appLimit:
            if compact { return "App limit reached" }
            return "Stopped: used its " + (limit.map { wording.bytes($0) + " " } ?? "limit ") + "today"
        case .allowance:
            return compact ? "No data left today" : "Stopped: today's data is used up" + tried
        case .blocked, nil: break
        }
        if rule?.state == .blocked { return time.map { "Tried at \($0)" } }
        if over, rule?.state == .essential { return compact ? "Still working" : "Always allowed · still working" }
        return nil
    }
}
