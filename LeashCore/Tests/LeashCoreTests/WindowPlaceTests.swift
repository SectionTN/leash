import Testing

@testable import LeashCore

struct WindowPlaceTests {
    /// A usable height of 640 points over a Dock of 70.
    let screen = 70.0...710.0

    @Test func aWindowOverTheDockStaysWhereItIs() {
        #expect(WindowPlace.bottom(200, height: 300, on: screen) == 200)
        #expect(WindowPlace.bottom(70, height: 640, on: screen) == 70)
    }

    @Test func aWindowThatGrewBehindTheDockMovesUpToIt() {
        #expect(WindowPlace.bottom(10, height: 500, on: screen) == 70)
        #expect(WindowPlace.bottom(-400, height: 640, on: screen) == 70)
    }

    @Test func aWindowTallerThanTheScreenStopsUnderTheMenuBar() {
        #expect(WindowPlace.bottom(10, height: 700, on: screen) == 10)
        #expect(WindowPlace.bottom(-60, height: 700, on: screen) == 10)
    }
}
