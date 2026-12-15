import Foundation
import Testing

@testable import HomerunService

@Suite("Rate limiter")
struct RateLimiterTests {

    @Test("a burst up to capacity, then a wait that matches the refill rate")
    func bucket() async {
        let limiter = RateLimiter(perMinute: 60)
        let start = Date(timeIntervalSince1970: 1_000)
        for _ in 0..<60 { #expect(await limiter.take("a", now: start) == nil) }
        let wait = await limiter.take("a", now: start)
        #expect(wait.map { abs($0 - 1) < 0.01 } == true)
        #expect(await limiter.take("b", now: start) == nil)
        #expect(await limiter.take("a", now: start.addingTimeInterval(1.01)) == nil)
    }
}
