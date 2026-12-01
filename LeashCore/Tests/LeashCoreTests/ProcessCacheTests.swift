import Testing

@testable import LeashCore

struct ProcessCacheTests {
    @Test func keepsEveryEntryUpToTheLimit() {
        var cache = ProcessCache<Int, String>(limit: 2)
        cache.insert("a", for: 1) { _ in false }
        cache.insert("b", for: 2) { _ in false }
        #expect(cache[1] == "a")
        #expect(cache[2] == "b")
    }

    @Test func dropsExitedProcessesPastTheLimit() {
        var cache = ProcessCache<Int, String>(limit: 2)
        for key in 1...3 { cache.insert("\(key)", for: key) { $0 == 3 } }
        #expect(cache.count == 1)
        #expect(cache[3] == "3")
        #expect(cache[1] == nil)
    }

    @Test func growsTheLimitWhenMostProcessesStillRun() {
        var cache = ProcessCache<Int, String>(limit: 2)
        var checks = 0
        for key in 1...6 {
            cache.insert("\(key)", for: key) { _ in
                checks += 1
                return true
            }
        }
        #expect(cache.count == 6)
        #expect(checks == 3)
    }
}
