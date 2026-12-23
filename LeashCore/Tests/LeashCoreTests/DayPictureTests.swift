import Testing

@testable import LeashCore

struct DayPictureTests {
    let sample = SampleDay()

    func digest(used: Bytes = 600, of limit: Bytes = 1_000) throws -> PlanDigest {
        var snapshot = sample.snapshot
        snapshot.todayTotal = UsageTotals(bytesIn: used * .megabyte, bytesOut: 0)
        snapshot.todayLimit = limit * .megabyte
        return try #require(sample.digest(snapshot))
    }

    @Test func aPlanShowsItsDay() throws {
        let digest = try digest()
        let day = LeashStatus.onPlan(digest).picture(at: 0.6)
        #expect(day == DayPicture(parts: digest.path, used: 0.6, clock: 0.6, mood: .room, asks: true))
        #expect(day.isTied)
    }

    @Test func aDayWithoutDataBorrowsASample() throws {
        let used = LeashStatus.onPlan(try digest())
        #expect(used.pictureWithData(at: 0.4) == used.picture(at: 0.4))
        let states: [LeashStatus] = [
            .onPlan(try digest(used: 0)), .notConnected, .filterOff, .paused(Pause(mode: .full)),
        ]
        for status in states {
            let day = status.pictureWithData(at: 0.4)
            #expect(day == .sample(at: 0.4))
            #expect(day.isTied && !day.isAsleep)
            #expect(abs(day.parts.reduce(0) { $0 + $1.share } - day.used) < 0.001)
        }
    }

    @Test(arguments: [(1_000, 1_000), (1_300, 1_000), (0, 0)] as [(Bytes, Bytes)])
    func theDogStopsAtTheAllowance(used: Bytes, limit: Bytes) throws {
        #expect(LeashStatus.onPlan(try digest(used: used, of: limit)).picture(at: 0).used == 1)
    }

    /// The menu bar icon shows a used-up day before a new app too.
    @Test func aUsedUpDayComesBeforeANewApp() throws {
        let digest = try digest(used: 1_000)
        #expect(digest.newAppCount == 1)
        #expect(!LeashStatus.onPlan(digest).picture(at: 0).asks)
    }

    @Test func aPauseKeepsTheDayFromBeforeIt() throws {
        let digest = try digest()
        let paused = LeashStatus.paused(Pause(mode: .full))
        #expect(
            paused.picture(at: 0.6, before: digest)
                == DayPicture(parts: digest.path, used: 0.6, clock: 0.6, mood: .paused, pose: .nap))
        #expect(paused.picture(at: 0.6) == DayPicture(clock: 0.6, mood: .paused, pose: .nap))
    }

    @Test func everyOtherStatusHasItsOwnPose() {
        func look(_ status: LeashStatus) -> DayPicture { status.picture(at: 0.6) }
        #expect(look(.filterOff) == DayPicture(clock: 0.6, mood: .off, pose: .nap, face: nil))
        #expect(look(.notPlan(sample.network)) == DayPicture(clock: 0.6, mood: .noPlan, pose: .sit, face: nil))
        #expect(look(.notConnected) == DayPicture(clock: 0.6, mood: .offline, pose: .sit, face: .offline))
        #expect(look(.unreachable) == DayPicture(clock: 0.6, mood: .attention, pose: .stand, face: .unknown))
        #expect(look(.setupNeeded) == DayPicture(clock: 0.6, mood: .room, pose: .stand))
        for status: LeashStatus in [.loading, .checkingNetwork, .unidentified] {
            #expect(look(status) == DayPicture(clock: 0.6, mood: .offline, pose: .sit, face: .unknown))
        }
    }
}
