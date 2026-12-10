import Vapor

/// Limits calls per client address, for the routes that come before a session exists.
struct RateLimitMiddleware: AsyncMiddleware {

    let limiter: RateLimiter

    func respond(to request: Request, chainingTo next: any AsyncResponder) async throws -> Response {
        let address = request.peerAddress?.ipAddress ?? request.remoteAddress?.ipAddress ?? "unknown"
        if let wait = await limiter.take(address) { throw Self.tooMany(wait) }
        return try await next.respond(to: request)
    }

    static func tooMany(_ wait: TimeInterval) -> Abort {
        Abort(.tooManyRequests, headers: ["Retry-After": String(Int(wait.rounded(.up)))], reason: "Too many requests. Try again shortly.")
    }
}
