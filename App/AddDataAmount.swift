import Foundation
import LeashCore
import Observation

/// Holds the amount in memory so views that read it follow a change.
@MainActor @Observable
private final class AddDataStore {
    static let shared = AddDataStore()
    static let key = "addDataAmount"

    var amount = AddDataAmount.amount(saved: UserDefaults.standard.integer(forKey: AddDataStore.key))
}

extension AddDataAmount {
    /// What every Add button and top-up adds, chosen in Settings and kept in UserDefaults.
    @MainActor static var current: Bytes {
        get { AddDataStore.shared.amount }
        set {
            AddDataStore.shared.amount = newValue
            UserDefaults.standard.set(Int(newValue), forKey: AddDataStore.key)
        }
    }

    /// "Add 200 MB"
    @MainActor static var title: String { Wording.current.addData(current) }
    @MainActor static var accessibilityTitle: String { Wording.current.forVoiceOver.addData(current) }
}
