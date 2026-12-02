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

    /// The row's second line: why the app is cut, when a blocked app tried, or what kind of app it is.
    public func note(over: Bool, wording: Wording) -> String? {
        let tried = triedAt.map { " · tried at \(wording.time($0))" } ?? ""
        switch cut {
        case .unknown: return "Blocked: new app" + tried
        case .appLimit: return "Stopped: used its " + (limit.map { wording.bytes($0) + " " } ?? "limit ") + "today"
        case .allowance: return "Stopped: today's data is used up" + tried
        case .blocked, nil: break
        }
        if rule?.state == .blocked { return triedAt.map { "Tried at \(wording.time($0))" } }
        if over, rule?.state == .essential { return "Always allowed · still working" }
        switch app {
        case .named, .identifier: return "Runs without a window"
        case .signed, .simulator, .other: return nil
        }
    }
}
