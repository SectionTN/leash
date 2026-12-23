import CoreGraphics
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

    @Test func aWindowThatChangesItsWidthKeepsItsCentre() {
        #expect(WindowPlace.left(400, width: 380, was: 640, on: 0...1_512) == 530)
        #expect(WindowPlace.left(530, width: 640, was: 380, on: 0...1_512) == 400)
        #expect(WindowPlace.left(530, width: 380, was: 380, on: 0...1_512) == 530)
    }

    @Test func aWiderWindowStaysBetweenTheSidesOfTheScreen() {
        #expect(WindowPlace.left(20, width: 640, was: 380, on: 0...1_512) == 0)
        #expect(WindowPlace.left(1_100, width: 640, was: 380, on: 0...1_512) == 872)
        #expect(WindowPlace.left(-900, width: 640, was: 380, on: -1_000...0) == -1_000)
    }

    @Test func aWindowOverTwoScreensIsOnTheOneThatHoldsMostOfIt() {
        let screens = [
            CGRect(x: 0, y: 0, width: 1_512, height: 982), CGRect(x: 1_512, y: 200, width: 1_920, height: 1_080),
        ]
        #expect(WindowPlace.screen(of: CGRect(x: 1_400, y: 300, width: 380, height: 500), among: screens) == 1)
        #expect(WindowPlace.screen(of: CGRect(x: 1_200, y: 300, width: 380, height: 500), among: screens) == 0)
        #expect(WindowPlace.screen(of: CGRect(x: -900, y: 300, width: 380, height: 500), among: screens) == nil)
    }
}
