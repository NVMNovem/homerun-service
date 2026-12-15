import Foundation

/// A token bucket per key: `capacity` calls at once, refilled evenly over a minute.
public actor RateLimiter {

    private struct Bucket { var tokens: Double; var updatedAt: Date }

    private let capacity: Double
    private var buckets: [String: Bucket] = [:]

    public init(perMinute: Int) {
        self.capacity = Double(max(1, perMinute))
    }

    /// Takes one token for `key`; returns the seconds to wait when there is none.
    public func take(_ key: String, now: Date = Date()) -> TimeInterval? {
        let rate = capacity / 60
        var bucket = buckets[key] ?? Bucket(tokens: capacity, updatedAt: now)
        bucket.tokens = min(capacity, bucket.tokens + max(0, now.timeIntervalSince(bucket.updatedAt)) * rate)
        bucket.updatedAt = now
        defer {
            buckets[key] = bucket
            if buckets.count > 10_000 { prune(now: now) }
        }
        guard bucket.tokens >= 1 else { return (1 - bucket.tokens) / rate }
        bucket.tokens -= 1
        return nil
    }

    /// Forgets buckets that have refilled, so the table cannot grow without bound.
    private func prune(now: Date) {
        let full = capacity / (capacity / 60)
        buckets = buckets.filter { now.timeIntervalSince($0.value.updatedAt) < full }
    }
}
