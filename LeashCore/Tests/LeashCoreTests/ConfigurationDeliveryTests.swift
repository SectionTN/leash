import Testing

@testable import LeashCore

@MainActor
struct ConfigurationDeliveryTests {
    private enum Failure: Error { case refused }
    private func connect() {}

    @Test func onlyTheNewestEditSendsAfterSharingAConnectionCheck() async throws {
        let writes = ConfigurationDelivery()
        var sent: [Int] = []
        let older = try await writes.send {
            let newer = try await writes.send(connect: { 2 }, apply: { sent.append($0) })
            #expect(newer)
            return 1
        } apply: {
            sent.append($0)
        }
        #expect(!older)
        #expect(sent == [2])
        #expect(!writes.needsResync)
    }

    @Test func aLateSuccessCannotHideARefusalOrCancelTheRetry() async throws {
        let writes = ConfigurationDelivery()
        _ = try await writes.send(connect: connect) { _ in }
        let older = try await writes.send(connect: connect) { _ in
            await #expect(throws: Failure.refused) {
                try await writes.send(connect: connect) { _ in throw Failure.refused }
            }
        }
        #expect(!older)
        #expect(writes.needsResync)
    }

    @Test func aLateErrorCannotUndoANewerSuccess() async throws {
        let writes = ConfigurationDelivery()
        let older = try await writes.send(connect: connect) { _ in
            let newer = try await writes.send(connect: connect) { _ in }
            #expect(newer)
            throw Failure.refused
        }
        #expect(!older)
        #expect(!writes.needsResync)
    }

    @Test func anEditThatFailsOnDiskStillSupersedesThePreviousReply() async throws {
        let writes = ConfigurationDelivery()
        let older = try await writes.send(connect: connect) { _ in writes.invalidate() }
        #expect(!older)
        #expect(writes.needsResync)
    }
}
