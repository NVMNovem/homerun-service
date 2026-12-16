import Foundation
import GitHubAccessVapor
import Vapor

/// `GET /v1/events`: the WebSocket a serving Mac keeps open. The Mac says `hello` with its targets,
/// the service checks that the signed-in user administers each of them, then forwards their
/// `workflow_job` webhooks and watches the Mac's heartbeats (`Docs/API.md`).
struct EventController: RouteCollection {

    let context: ServiceContext

    static let maxTargets = 50

    func boot(routes: any RoutesBuilder) throws {
        routes.grouped("v1")
            .grouped(SessionAuthenticator(sessions: context.sessions, limiter: context.apiLimiter))
            // Synchronous on purpose: handlers must be in place before the first frame arrives,
            // which an async upgrade handler does not guarantee (the Mac sends hello at once).
            .webSocket("events", maxFrameSize: .init(integerLiteral: 65_536)) { (request: Request, socket: WebSocket) in
                guard let session = try? request.serviceSession else { _ = socket.close(code: .policyViolation); return }
                let link = EventLink(context: context, session: session, socket: socket, logger: request.logger)
                socket.pingInterval = .seconds(Int64(EventHub.heartbeatSeconds))
                socket.onText { _, text async in await link.receive(text) }
                socket.onClose.whenComplete { _ in Task { await link.closed() } }
                // A Mac that does not say `hello` within 10 seconds is disconnected.
                socket.eventLoop.scheduleTask(in: .seconds(10)) { Task { await link.requireHello() } }
            }
    }

    /// Validates a `hello` and finds the installation of each target. Throws a reason to refuse.
    static func watch(for hello: EventMessage.Hello, session: ServiceSession, context: ServiceContext) async throws -> MacWatch {
        guard RunnerController.isRunnerName(hello.mac) else { throw Refused("mac is 1–64 letters, digits, '-', '_' or '.'.") }
        guard !hello.targets.isEmpty, hello.targets.count <= maxTargets else { throw Refused("Name 1 to \(maxTargets) targets.") }
        if let variable = hello.variable {
            guard variable.name.hasPrefix(RunnerController.variablePrefix), variable.name.count <= 100,
                  variable.name.unicodeScalars.allSatisfy({ ($0.isASCII && CharacterSet.alphanumerics.contains($0)) || $0 == "_" }) else {
                throw Refused("A Mac may only use variables that start with \(RunnerController.variablePrefix).")
            }
            guard (1...1_024).contains(variable.serving_value.utf8.count), (1...1_024).contains(variable.fallback_value.utf8.count) else {
                throw Refused("A variable value is 1 to 1,024 bytes.")
            }
        }
        var targets: [MacWatch.Target] = []
        for raw in hello.targets {
            let target: RunnerTarget
            do { target = try raw.validated() } catch { throw Refused("\(raw) is not a GitHub account or repository.") }
            switch try await context.adminCheck.decide(login: session.login, target: target) {
            case .admin(let installationID): targets.append(MacWatch.Target(target: target, installationID: installationID))
            case .notAdmin: throw Refused("\(session.login) is not an admin of \(target).")
            case .notInstalled: throw Refused("The App is not installed on \(target.owner), or cannot see \(target).")
            }
        }
        return MacWatch(login: session.login, mac: hello.mac, targets: targets, variable: hello.variable,
                        limitSeconds: hello.limit_seconds, serving: hello.serving)
    }

    struct Refused: Error { var reason: String; init(_ reason: String) { self.reason = reason } }
}

/// One Mac's socket. An actor, so its frames are handled one at a time.
actor EventLink {

    private let context: ServiceContext
    private let session: ServiceSession
    private let socket: WebSocket
    private let logger: Logger
    private var id: UUID?
    private var clean = false
    private var done = false

    init(context: ServiceContext, session: ServiceSession, socket: WebSocket, logger: Logger) {
        self.context = context
        self.session = session
        self.socket = socket
        self.logger = logger
    }

    func receive(_ text: String) async {
        guard !done else { return }
        guard let type = try? JSONDecoder().decode(EventMessage.Envelope.self, from: Data(text.utf8)).type else {
            return await refuse("Each frame is a JSON object with a type.")
        }
        do {
            switch (type, id) {
            case ("hello", nil):
                guard let hello = try? JSONDecoder().decode(EventMessage.Hello.self, from: Data(text.utf8)) else {
                    return await refuse("hello needs mac, targets and serving.")
                }
                let watch = try await EventController.watch(for: hello, session: session, context: context)
                let socket = socket
                let connected = try await context.events.connect(
                    watch, send: { text in socket.send(text) }, close: { _ = socket.close(code: .goingAway) })
                id = connected.id
                try await socket.send(EventMessage.encode(connected.welcome))
                logger.info("\(watch.mac) of \(watch.login) connected for \(watch.targets.map(\.target.description).joined(separator: ", ")).")
            case ("hello", .some):
                await refuse("hello only once.")
            case (_, nil):
                await refuse("Say hello first.")
            case let ("heartbeat", .some(id)):
                let serving = (try? JSONDecoder().decode(EventMessage.Heartbeat.self, from: Data(text.utf8)))?.serving
                try await context.events.seen(id, serving: serving)
            case ("bye", .some):
                clean = true
                try await socket.close(code: .normalClosure)
            case let (_, .some(id)):
                try await context.events.seen(id)
            }
        } catch let refused as EventController.Refused {
            await refuse(refused.reason)
        } catch {
            logger.error("Event socket of \(session.login): \(error)")
            await refuse("The service could not handle that frame.")
        }
    }

    /// Closes a socket that never said hello.
    func requireHello() async {
        guard id == nil, !done else { return }
        await refuse("Say hello within 10 seconds.")
    }

    func closed() async {
        guard !done else { return }
        done = true
        guard let id else { return }
        do { try await context.events.disconnect(id, clean: clean) } catch {
            logger.error("Could not save the watch of \(session.login): \(error)")
        }
    }

    private func refuse(_ reason: String) async {
        try? await socket.send(EventMessage.encode(EventMessage.Refusal(reason: reason)))
        try? await socket.close(code: .policyViolation)
    }
}
