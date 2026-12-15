import GitHubAccessVapor
import Vapor

/// Turns GitHub's refusals into answers the Mac can act on, without letting GitHub's `401`/`403`
/// look like the service's own (which mean "sign in again" and "not an admin").
struct GitHubErrorMiddleware: AsyncMiddleware {

    func respond(to request: Request, chainingTo next: any AsyncResponder) async throws -> Response {
        do {
            return try await next.respond(to: request)
        } catch let error as GitHubAPIError {
            request.logger.warning("GitHub answered \(error.status): \(error.message)")
            switch error.kind {
            case .notFound:
                throw Abort(.notFound, reason: "GitHub does not know it, or the App cannot see it.")
            case .rateLimited(let resetAt):
                let wait = max(1, Int((resetAt ?? Date().addingTimeInterval(60)).timeIntervalSinceNow))
                throw Abort(.serviceUnavailable, headers: ["Retry-After": String(wait)], reason: "GitHub's rate limit is spent.")
            case .unprocessable:
                throw Abort(.conflict, reason: "GitHub refused it: \(error.message)")
            case .forbidden:
                throw Abort(.badGateway, reason: "The App lacks a permission for this. Check the App's permissions and accept pending changes on the installation.")
            default:
                throw Abort(.badGateway, reason: "GitHub did not answer as expected.")
            }
        }
    }
}
