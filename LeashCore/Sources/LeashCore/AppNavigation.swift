import Foundation

/// Navigation across the two groups of editable rows in the menu bar popover.
public enum AppNavigation {
    case next, previous
    case letter(Character)

    public func target(
        in rows: [AppKey], after current: AppKey?, name: (AppKey) -> String = { $0.shortName }
    ) -> AppKey? {
        guard !rows.isEmpty else { return nil }
        let index = current.flatMap { rows.firstIndex(of: $0) }
        switch self {
        case .next: return rows[((index ?? -1) + 1) % rows.count]
        case .previous: return rows[((index ?? 0) + rows.count - 1) % rows.count]
        case .letter(let key):
            for offset in 1...rows.count {
                let row = rows[((index ?? -1) + offset) % rows.count]
                if name(row).range(
                    of: String(key), options: [.anchored, .caseInsensitive, .diacriticInsensitive],
                    locale: .current) != nil
                {
                    return row
                }
            }
            return nil
        }
    }
}
