import Foundation

/// Something on the plan that waits for the user: a new app that tried today, or an app cut at its own limit.
public enum Notice: Hashable, Sendable, Identifiable {
    case newApp(AppKey, triedAt: Date)
    case limitReached(AppKey, limit: Bytes, triedAt: Date?)

    /// An app can't be new and over its own limit at once, so the app alone names the notice.
    public var id: AppKey { app }

    public var app: AppKey {
        switch self {
        case .newApp(let app, _), .limitReached(let app, _, _): app
        }
    }

    /// The app's name comes from the caller, which can look it up on this Mac.
    public func title(name: String, wording: Wording) -> String {
        switch self {
        case .newApp: "\(name) is new here"
        case .limitReached(_, let limit, _): "\(name) used its \(wording.bytes(limit)) for today"
        }
    }

    /// "Dropbox is new here. Blocked. Tried at 14:31."
    public func accessibilityLabel(name: String, wording: Wording) -> String {
        let voice = wording.forVoiceOver
        return voice.sentences([title(name: name, wording: voice), detail(voice)])
    }

    public func detail(_ wording: Wording) -> String {
        switch self {
        case .newApp(_, let triedAt): "Blocked · tried at \(wording.time(triedAt))"
        case .limitReached(_, _, let triedAt):
            "Stopped until midnight" + (triedAt.map { " · tried at \(wording.time($0))" } ?? "")
        }
    }
}
