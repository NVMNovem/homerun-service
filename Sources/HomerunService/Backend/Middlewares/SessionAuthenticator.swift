import Vapor

/// Requires `Authorization: Bearer hrs_…` from a live session and makes it available as
/// `request.serviceSession`. Anything else is `401`, which tells the Mac to sign in again.
struct SessionAuthenticator: AsyncMiddleware {

    let sessions: SessionStore
    let limiter: RateLimiter

    func respond(to request: Request, chainingTo next: any AsyncResponder) async throws -> Response {
        guard let bearer = request.headers.bearerAuthorization?.token,
              let session = try await sessions.session(for: bearer) else {
            throw Abort(.unauthorized, reason: "Sign in to the Homerun service again.")
        }
        if let wait = await limiter.take(session.hash) {
            throw RateLimitMiddleware.tooMany(wait)
        }
        request.storage[SessionKey.self] = session
        return try await next.respond(to: request)
    }
}

private struct SessionKey: StorageKey { typealias Value = ServiceSession }

extension Request {

    /// The signed-in Mac. Only set behind ``SessionAuthenticator``.
    var serviceSession: ServiceSession {
        get throws {
            guard let session = storage[SessionKey.self] else { throw Abort(.unauthorized) }
            return session
        }
    }
}
