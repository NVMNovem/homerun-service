import Foundation
import NIOConcurrencyHelpers
import Testing
import Vapor

@testable import HomerunService

@Suite("EventController")
struct EventControllerTests {

    /// Frames a test client received, with a way to wait for the next ones.
    final class Received: @unchecked Sendable {
        private let lock = NIOLock()
        private var frames: [String] = []
        func add(_ frame: String) { lock.withLock { frames.append(frame) } }
        var all: [String] { lock.withLock { frames } }

        func wait(for count: Int) async throws -> [String] {
            for _ in 0..<200 where all.count < count { try await Task.sleep(for: .milliseconds(10)) }
            return all
        }
    }

    func withServer(_ body: (ServiceHarness, Int) async throws -> Void) async throws {
        try await ServiceHarness.run { harness in
            try await harness.app.server.start(address: .hostname("127.0.0.1", port: 0))
            let port = harness.app.http.server.shared.localAddress?.port ?? 0
            do { try await body(harness, port) } catch {
                await harness.app.server.shutdown()
                throw error
            }
            await harness.app.server.shutdown()
        }
    }

    func connect(_ port: Int, session: String, received: Received) async throws -> WebSocket {
        let socket = NIOLockedValueBox<WebSocket?>(nil)
        var headers = HTTPHeaders()
        headers.bearerAuthorization = .init(token: session)
        try await WebSocket.connect(to: "ws://127.0.0.1:\(port)/v1/events", headers: headers,
                                    on: MultiThreadedEventLoopGroup.singleton) { ws in
            ws.onText { _, text in received.add(text) }
            socket.withLockedValue { $0 = ws }
        }.get()
        // The connect future can succeed before the upgrade; a refused upgrade never gets here.
        for _ in 0..<200 {
            if let ws = socket.withLockedValue({ $0 }) { return ws }
            try await Task.sleep(for: .milliseconds(10))
        }
        throw Abort(.unauthorized, reason: "no WebSocket upgrade")
    }

    @Test("hello, welcome, a pushed job, and bye")
    func roundTrip() async throws {
        try await withServer { harness, port in
            let received = Received()
            let socket = try await connect(port, session: try await harness.session("damian"), received: received)
            let hello = EventMessage.Hello(mac: "mini", targets: [RunnerTarget(owner: "funico-nv")],
                                           variable: .init(name: "HOMERUN_RUNNER", serving_value: "homerun", fallback_value: "ubuntu-24.04"))
            try await socket.send(EventMessage.encode(hello))
            let welcome = try await received.wait(for: 1)
            #expect(welcome.first?.contains(#""type":"welcome""#) == true)
            #expect(await harness.app.homerun.events.liveKeys() == ["damian/mini"])

            try await harness.app.homerun.events.route(jobEvent("queued", id: 61))
            let frames = try await received.wait(for: 2)
            #expect(frames.count == 2 && frames[1].contains(#""id":61"#))

            try await socket.send(EventMessage.encode(EventMessage.Bye()))
            try await socket.onClose.get()
            for _ in 0..<100 {
                if await harness.app.homerun.events.liveKeys().isEmpty { break }
                try await Task.sleep(for: .milliseconds(10))
            }
            #expect(try await harness.app.homerun.watches.watch("damian/mini")?.serving == false)
        }
    }

    @Test("a hello for a target the user does not administer is refused and closed")
    func refused() async throws {
        try await withServer { harness, port in
            let received = Received()
            let socket = try await connect(port, session: try await harness.session("dev"), received: received)
            try await socket.send(EventMessage.encode(EventMessage.Hello(mac: "mini", targets: [RunnerTarget(owner: "funico-nv")])))
            try await socket.onClose.get()
            #expect(received.all.first?.contains(#""type":"error""#) == true)
            #expect(received.all.first?.contains("not an admin") == true)
            #expect(await harness.app.homerun.events.liveKeys().isEmpty)
        }
    }

    @Test("without a session there is no socket")
    func unauthorized() async throws {
        try await withServer { _, port in
            await #expect(throws: (any Error).self) {
                _ = try await connect(port, session: "hrs_wrong", received: Received())
            }
        }
    }
}
