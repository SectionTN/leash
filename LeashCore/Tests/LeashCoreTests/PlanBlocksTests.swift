import Foundation
import Testing

@testable import LeashCore

struct PlanBlocksTests {
    let sample = SampleDay()
    let second = Plan(name: "Office", size: .gigabyte, periodDays: 30, startDay: calendarDay("2026-12-01"))

    @Test func eachNetworkShowsOnlyAttemptsOnItsPlan() {
        var blocks = PlanBlocks()
        blocks.noteBlocked(sample.slack, on: sample.planID, at: sample.now)
        #expect(blocks.attempts(on: nil).isEmpty)
        #expect(blocks.attempts(on: second.id).isEmpty)
        blocks.noteBlocked(sample.slack, on: second.id, at: sample.now + 1)
        #expect(blocks.attempts(on: sample.planID) == [sample.slack: sample.now])
        #expect(blocks.attempts(on: second.id) == [sample.slack: sample.now + 1])
    }

    @Test func changingARuleForgetsAttemptsOnThatPlanOnly() {
        var old = sample.configuration
        old.plans.append(second)
        var blocks = PlanBlocks()
        blocks.noteBlocked(sample.slack, on: sample.planID, at: sample.now)
        blocks.noteBlocked(sample.dropbox, on: sample.planID, at: sample.now)
        blocks.noteBlocked(sample.slack, on: second.id, at: sample.now)
        var edited = old
        edited.rules[sample.planID]?[sample.slack] = nil
        edited.rules[sample.planID]?[sample.dropbox] = AppRule(state: .allowed)
        blocks.reconfigure(from: old, to: edited)
        #expect(blocks.attempts(on: sample.planID).isEmpty)
        #expect(blocks.attempts(on: second.id) == [sample.slack: sample.now])
        blocks.reconfigure(from: edited, to: sample.configuration)
        #expect(blocks.attempts(on: second.id).isEmpty)
    }

    @Test func changingTheDefaultForgetsOnlyAppsWithoutARule() {
        var blocks = PlanBlocks()
        blocks.noteBlocked(sample.slack, on: sample.planID, at: sample.now)
        blocks.noteBlocked(sample.dropbox, on: sample.planID, at: sample.now)
        var edited = sample.configuration
        edited.newApps = .allowAndCount
        blocks.reconfigure(from: sample.configuration, to: edited)
        #expect(blocks.attempts(on: sample.planID) == [sample.slack: sample.now])
    }
}
