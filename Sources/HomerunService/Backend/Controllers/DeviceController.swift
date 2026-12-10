import Vapor

/// Signing a Mac in with GitHub's device flow, proxied so the Mac needs only the service's address.
///
/// `POST /v1/device/start` → the code to show the person; `POST /v1/device/poll` until it answers
/// `complete` with a session. The service never sees a password, and keeps no GitHub user token.
struct DeviceController: RouteCollection {

    let context: ServiceContext

    func boot(routes: any RoutesBuilder) throws {
        let device = routes.grouped("v1", "device").grouped(RateLimitMiddleware(limiter: context.deviceLimiter))
        device.post("start", use: start)
        device.post("poll", use: poll)
        routes.grouped("v1").grouped(SessionAuthenticator(sessions: context.sessions, limiter: context.apiLimiter))
            .delete("session", use: signOut)
    }

    func start(request: Request) async throws -> ServiceAPI.DeviceStart {
        let registration = try await context.requireRegistration()
        let started = try await context.deviceAuthorizer.start(clientID: registration.clientID)
        return ServiceAPI.DeviceStart(
            device_code: started.deviceCode, user_code: started.userCode, verification_uri: started.verificationURI,
            expires_in: started.expiresIn, interval: started.interval
        )
    }

    func poll(request: Request) async throws -> Response {
        let registration = try await context.requireRegistration()
        let body = try request.content.decode(ServiceAPI.DevicePollRequest.self)
        guard !body.device_code.isEmpty, body.device_code.count < 200 else { throw Abort(.badRequest, reason: "device_code is missing.") }
        let machine = body.machine.map { String($0.prefix(64)).filter { $0.isLetter || $0.isNumber || " -_.".contains($0) } }

        switch try await context.deviceAuthorizer.poll(
            clientID: registration.clientID, clientSecret: registration.clientSecret, deviceCode: body.device_code
        ) {
        case .pending:
            return try await ServiceAPI.DevicePollResponse(status: "pending").encodeResponse(for: request)
        case .slowDown(let interval):
            return try await ServiceAPI.DevicePollResponse(status: "slow_down", interval: interval).encodeResponse(for: request)
        case .expired:
            throw Abort(.gone, reason: "The sign-in code expired. Start again.")
        case .denied:
            throw Abort(.forbidden, reason: "The sign-in was cancelled on GitHub.")
        case .signedIn(let login):
            let bearer = try await context.sessions.create(login: login, machine: machine)
            await context.record(AuditEntry(actor: login, machine: machine, action: .sessionCreated), logger: request.logger)
            let response = try await ServiceAPI.DevicePollResponse(status: "complete", login: login, session: bearer)
                .encodeResponse(status: .created, for: request)
            response.headers.cacheControl = .init(noStore: true)
            return response
        }
    }

    func signOut(request: Request) async throws -> HTTPStatus {
        if let bearer = request.headers.bearerAuthorization?.token { try await context.sessions.revoke(bearer: bearer) }
        return .noContent
    }
}
