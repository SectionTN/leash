import Testing

@testable import LeashCore

struct AppNavigationTests {
    let rows: [AppKey] = [.named("Mail"), .named("Safari"), .named("Music")]

    @Test func arrowsFollowTheVisibleOrderAndWrap() {
        #expect(AppNavigation.next.target(in: rows, after: nil) == rows.first)
        #expect(AppNavigation.next.target(in: rows, after: rows.first) == rows[1])
        #expect(AppNavigation.previous.target(in: rows, after: rows.first) == rows.last)
        #expect(AppNavigation.next.target(in: rows, after: rows.last) == rows.first)
    }

    @Test func jumpingByLetterCyclesThroughMatchingDisplayNames() {
        #expect(AppNavigation.letter("m").target(in: rows, after: rows.first) == rows.last)
        #expect(AppNavigation.letter("M").target(in: rows, after: rows.last) == rows.first)
        #expect(AppNavigation.letter("p").target(in: rows, after: nil) { _ in "Podcasts" } == rows.first)
        #expect(AppNavigation.letter("X").target(in: rows, after: nil) == nil)
    }

    @Test func refreshCanRemoveTheCurrentAppOrAllApps() {
        #expect(AppNavigation.previous.target(in: rows, after: .named("Notes")) == rows.last)
        #expect(AppNavigation.next.target(in: [], after: rows.first) == nil)
    }
}
