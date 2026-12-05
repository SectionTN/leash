import Foundation

/// The main window's sortable columns.
public enum AppSortKey: String, Codable, Hashable, Sendable {
    case name, state, limit, today, status
}

/// Sorts by the column, then by name, then by the key, so equal rows keep one order between refreshes.
public func sorted(
    _ lines: [AppLine], by key: AppSortKey, ascending: Bool, name: (AppKey) -> String
) -> [AppLine] {
    let names = Dictionary(lines.map { ($0.app, name($0.app)) }, uniquingKeysWith: { first, _ in first })
    func byName(_ first: AppLine, _ second: AppLine) -> ComparisonResult {
        (names[first.app] ?? "").localizedStandardCompare(names[second.app] ?? "")
    }
    func column(_ first: AppLine, _ second: AppLine) -> ComparisonResult {
        switch key {
        case .name: byName(first, second)
        case .state: compare(stateRank(first.rule?.state), stateRank(second.rule?.state))
        case .limit: compare(first.rule?.dailyLimit ?? -1, second.rule?.dailyLimit ?? -1)
        case .today: compare(first.today, second.today)
        case .status: compare(statusRank(first), statusRank(second))
        }
    }
    return lines.sorted { first, second in
        let primary = column(first, second)
        if primary != .orderedSame { return (primary == .orderedAscending) == ascending }
        let tie = byName(first, second)
        if tie != .orderedSame { return tie == .orderedAscending }
        return String(describing: first.app) < String(describing: second.app)
    }
}

/// The lines in an order held on screen: each keeps its place, gone apps leave, and unknown ones join at the end.
public func keepingOrder(_ order: [AppKey], _ lines: [AppLine]) -> [AppLine] {
    let byApp = Dictionary(lines.map { ($0.app, $0) }, uniquingKeysWith: { first, _ in first })
    let known = Set(order)
    return order.compactMap { byApp[$0] } + lines.filter { !known.contains($0.app) }
}

private func compare<Value: Comparable>(_ first: Value, _ second: Value) -> ComparisonResult {
    first < second ? .orderedAscending : first > second ? .orderedDescending : .orderedSame
}

/// New, then Allowed, Always Allowed and Blocked, the order of the state menu.
private func stateRank(_ state: AppState?) -> Int {
    switch state {
    case nil: 0
    case .allowed: 1
    case .essential: 2
    case .blocked: 3
    }
}

/// A stopped app after one that only tried, and a later try after an earlier one.
private func statusRank(_ line: AppLine) -> Double {
    (line.cut == nil ? 0 : 1e12) + (line.triedAt?.timeIntervalSince1970 ?? 0)
}
