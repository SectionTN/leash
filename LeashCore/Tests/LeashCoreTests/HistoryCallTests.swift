import Foundation
import Testing

@testable import LeashCore

struct HistoryCallTests {
    let sample = SampleDay()

    var request: HistoryRequest {
        HistoryRequest(planID: sample.planID, from: day("2026-12-01", sample.utc), to: day("2026-12-02", sample.utc))
    }

    var saved: UsageHistory {
        let hour = HourUsage(
            start: day("2026-12-01 09:00", sample.utc), totals: UsageTotals(bytesIn: 100, bytesOut: 10))
        return UsageHistory(hours: [hour], apps: [], firstHour: hour.start)
    }

    @Test func aRequestIsAnsweredAsJSON() throws {
        let answer = HistoryAnswer(to: try JSONEncoder.leash.encode(request)) { asked in
            #expect(asked == request)
            return saved
        }
        #expect(answer.refusal == nil)
        #expect(try JSONDecoder.leash.decode(UsageHistory.self, from: try #require(answer.history)) == saved)
    }

    @Test func aRequestTooLongIsRefusedBeforeItIsDecoded() throws {
        var padded = try JSONEncoder.leash.encode(request)
        padded.append(Data(repeating: 0x20, count: HistoryAnswer.longestRequest))
        var read = false
        let answer = HistoryAnswer(to: padded) { _ in
            read = true
            return saved
        }
        #expect(answer == HistoryAnswer(history: nil, refusal: "the request is too long"))
        #expect(!read)
    }

    @Test func aRequestThatDoesNotDecodeIsRefused() {
        for junk in [Data(), Data("{}".utf8), Data("[1, 2".utf8), Data([0xff, 0x00, 0xfe])] {
            let answer = HistoryAnswer(to: junk) { _ in saved }
            #expect(answer == HistoryAnswer(history: nil, refusal: "the request doesn't decode"))
        }
    }

    @Test func everyFailedReadIsARefusalWithItsReason() throws {
        struct Unexpected: Error {}
        let json = try JSONEncoder.leash.encode(request)
        let unopened = UsageStoreError.sqlite(code: 14, message: "unable to open database file")
        let failures: [(any Error, String)] = [
            (UsageReaderError.badRange, "the range is empty or longer than Leash keeps"),
            (UsageReaderError.unavailable, "there is no usage store"),
            (UsageStoreError.noSchema, "the usage store has no usage table"),
            (UsageStoreError.newerSchema(2), "the usage store was written by a newer Leash"),
            (unopened, "the usage store can't be read: unable to open database file (14)"),
            (Unexpected(), "history couldn't be read"),
        ]
        for (error, reason) in failures {
            let answer = HistoryAnswer(to: json) { _ in throw error }
            #expect(answer == HistoryAnswer(history: nil, refusal: reason))
        }
    }

    @Test func historyIsAskedOnlyFromAnExtensionThatAnswersIt() {
        #expect(HistoryFailure.beforeSending(to: nil) == .unreachable)
        var old = sample.snapshot
        old.serviceVersion = 1
        #expect(HistoryFailure.beforeSending(to: old) == .unsupported)
        #expect(HistoryFailure.beforeSending(to: sample.snapshot) == nil)
    }

    @Test func theLastDaysEndWithToday() {
        func last(_ days: Int) -> HistoryRequest? {
            HistoryRequest.lastDays(days, planID: sample.planID, now: sample.now, calendar: sample.utc)
        }
        #expect(last(1) == request)
        #expect(last(7)?.from == day("2026-11-25", sample.utc))
        #expect(last(7)?.to == day("2026-12-02", sample.utc))
        #expect(last(0) == nil)
        #expect(last(-3) == nil)
        #expect(last(.max) == nil)
    }

    @Test func aReaderWithoutItsFileAnswersWithARefusal() throws {
        let missing = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let reader = UsageReader(url: missing.appendingPathComponent("usage.sqlite"))
        let answer = HistoryAnswer(to: try JSONEncoder.leash.encode(request)) { try reader.history($0) }
        #expect(answer.history == nil)
        #expect(answer.refusal?.hasPrefix("the usage store can't be read") == true)
    }
}
