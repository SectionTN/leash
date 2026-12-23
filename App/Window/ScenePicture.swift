import LeashCore
import SwiftUI

extension FilterControl {
    /// What the scene of a plan shows: today for the plan the Mac is on, or why Leash isn't counting.
    func picture(of plan: Plan?) -> DayPicture {
        let clock = DayClock.fraction(of: now, calendar: .leash)
        let digest = plan.flatMap { $0.id == currentPlanID ? lastDigest : nil }
        let isStopped = StateNotice(control: self, openSetup: {}) != nil
        if !isStopped, let digest {
            var day = LeashStatus.onPlan(digest).picture(at: clock)
            // The waves of a new app would cross the bars of the period.
            day.asks = false
            return day
        }
        if isStopped || plan == nil || reachable == nil { return status.picture(at: clock, before: digest) }
        return DayPicture(clock: clock, mood: .noPlan, pose: .sit, face: nil)
    }
}
