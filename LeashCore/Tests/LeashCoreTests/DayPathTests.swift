import Foundation
import Testing

@testable import LeashCore

struct DayPathTests {
    let sample = SampleDay()

    func digest(used: Bytes, of limit: Bytes = 1_000) throws -> PlanDigest {
        var snapshot = sample.snapshot
        snapshot.todayTotal = UsageTotals(bytesIn: used * .megabyte, bytesOut: 0)
        snapshot.todayLimit = limit * .megabyte
        return try #require(sample.digest(snapshot))
    }

    func total(_ parts: [DayPart]) -> Double { parts.reduce(0) { $0 + $1.share } }

    func isClose(_ first: Double, _ second: Double) -> Bool { abs(first - second) < 0.000_000_1 }

    @Test func thePathListsTheAppsLargestFirstThenTheRest() throws {
        let path = try #require(sample.digest()).path
        #expect(path.map(\.app) == [sample.safari, sample.xcode, sample.mail, sample.node, nil])
        #expect(path.map(\.bytes) == [274, 200, 74, 22, 30].map { $0 * .megabyte })
        #expect(zip(path, [0.274, 0.2, 0.074, 0.022, 0.03]).allSatisfy { isClose($0.share, $1) })
        #expect(isClose(total(path), 0.6))
    }

    @Test func appsPastTheListedOnesJoinTheLastPart() throws {
        var configuration = sample.configuration
        var snapshot = sample.snapshot
        for (index, megabytes) in [60, 50, 40].enumerated() {
            let app = AppKey.signed(team: "T", identifier: "com.example.app\(index)")
            configuration.rules[sample.planID]?[app] = AppRule(state: .allowed)
            snapshot.apps.append(sample.line(app, Bytes(megabytes)))
        }
        snapshot.todayTotal = UsageTotals(bytesIn: 750 * .megabyte, bytesOut: 0)
        let digest = try #require(sample.digest(snapshot, configuration))
        let last = try #require(digest.path.last)
        #expect(digest.path.count == PlanDigest.shownApps + 1)
        #expect(last.app == nil)
        // The app with 40 MB, node with 22 MB and 30 MB for macOS.
        #expect(last.bytes == 92 * .megabyte)
        #expect(isClose(total(digest.path), 0.75))
    }

    /// Plain division adds up to a little under 1 at 1,022 and 1,255 MB.
    @Test(arguments: [1_000, 1_022, 1_255, 1_300, 7_000] as [Bytes])
    func useAtOrPastTheAllowanceFillsThePathExactly(used: Bytes) throws {
        let path = try digest(used: used).path
        #expect(total(path) == 1)
        #expect(isClose(path[0].share, 274 / Double(used)))
        #expect(path.reduce(0) { $0 + $1.bytes } == used * .megabyte)
    }

    @Test func dataUsedWithNoAllowanceFillsThePath() throws {
        #expect(total(try digest(used: 600, of: 0).path) == 1)
    }

    @Test func aDayWithNoDataHasNoPath() throws {
        #expect(try digest(used: 0).path.isEmpty)
        #expect(try digest(used: 0, of: 0).path.isEmpty)
    }

    @Test func anAppWithNoDataIsLeftOut() throws {
        var digest = try #require(sample.digest())
        digest.apps[3].today = 0
        #expect(digest.path.map(\.app) == [sample.safari, sample.xcode, sample.mail, nil])
        #expect(digest.path.last?.bytes == 52 * .megabyte)
    }

    @Test func appsCountedPastTheTotalStayInsideThePath() throws {
        let path = try digest(used: 300).path
        #expect(path.map(\.app) == [sample.safari, sample.xcode, sample.mail, sample.node])
        #expect(isClose(total(path), 0.3))
    }

    @Test func partsTooNarrowForAnIconBecomeOneLastSegment() {
        let parts = [
            DayPart(app: sample.safari, bytes: 500, share: 0.5), DayPart(app: sample.xcode, bytes: 125, share: 0.125),
            DayPart(app: sample.mail, bytes: 62, share: 0.062_5), DayPart(app: nil, bytes: 125, share: 0.125),
        ]
        // Mail is 25 points wide.
        #expect(
            DayPath.segments(parts, width: 400, smallest: 26) == [
                DaySegment(app: sample.safari, bytes: 500, x: 0, width: 200),
                DaySegment(app: sample.xcode, bytes: 125, x: 200, width: 50),
                DaySegment(app: nil, bytes: 187, x: 250, width: 75),
            ])
        #expect(
            DayPath.segments(parts, width: 400, smallest: 25).map(\.app)
                == [sample.safari, sample.xcode, sample.mail, nil])
        #expect(
            DayPath.segments(parts, width: 400, smallest: 201) == [
                DaySegment(app: nil, bytes: 812, x: 0, width: 325)
            ])
    }

    @Test func noSegmentIsAddedWhenEveryPartHasRoom() {
        let parts = [DayPart(app: sample.safari, bytes: 500, share: 0.5)]
        #expect(
            DayPath.segments(parts, width: 400, smallest: 26) == [
                DaySegment(app: sample.safari, bytes: 500, x: 0, width: 200)
            ])
    }

    @Test(arguments: [40, 600, 1_000, 1_300] as [Bytes], [320, 368, 747] as [Double])
    func theLastSegmentEndsAtTodaysUse(used: Bytes, width: Double) throws {
        let path = try digest(used: used).path
        let segments = DayPath.segments(path, width: width, smallest: 26)
        let last = try #require(segments.last)
        #expect(isClose(last.x + last.width, total(path) * width))
        #expect(isClose(last.x + last.width, min(1, Double(used) / 1_000) * width))
        #expect(zip(segments, segments.dropFirst()).allSatisfy { isClose($0.x + $0.width, $1.x) })
        #expect(segments.reduce(0) { $0 + $1.bytes } == path.reduce(0) { $0 + $1.bytes })
    }

    @Test func anEmptyDayHasNoSegment() {
        #expect(DayPath.segments([], width: 368, smallest: 26).isEmpty)
    }
}
