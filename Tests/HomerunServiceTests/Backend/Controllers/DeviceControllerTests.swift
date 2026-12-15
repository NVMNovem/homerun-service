import Foundation
import Testing
import VaporTesting

@testable import HomerunService

@Suite("Device-flow sign-in", .serialized)
struct DeviceControllerTests {

    @Test("start, pending, then a session that works and is stored only as a hash")
    func signsIn() async throws {
        try await ServiceHarness.run { harness in
            let started = try await harness.send(.POST, "v1/device/start").content.decode(ServiceAPI.DeviceStart.self)
            #expect(started.user_code == "ABCD-1234")

            harness.device.script(.pending, .slowDown(interval: 10), .signedIn(login: "damian"))
            let poll = ["device_code": started.device_code, "machine": "Damian's MacBook <Pro>"]
            do { let value = try await harness.send(.POST, "v1/device/poll", json: poll).content.decode(ServiceAPI.DevicePollResponse.self).status; #expect(value == "pending") }
            let slow = try await harness.send(.POST, "v1/device/poll", json: poll).content.decode(ServiceAPI.DevicePollResponse.self)
            #expect(slow.status == "slow_down" && slow.interval == 10)
            let done = try await harness.send(.POST, "v1/device/poll", json: poll)
            #expect(done.status == .created)
            let reply = try done.content.decode(ServiceAPI.DevicePollResponse.self)
            let session = try #require(reply.session)
            #expect(reply.login == "damian")

            do { let value = try await harness.send(.GET, "v1/runners?owner=funico-nv", session: session).status; #expect(value == .ok) }
            let stored = try harness.dataDirectoryText()
            #expect(!stored.contains(session))
            #expect(stored.contains(ServiceSession.hash(of: session)))
            let audit = try await harness.audit()
            #expect(audit.map(\.action) == [.sessionCreated])
            #expect(audit.first?.machine == "Damians MacBook Pro")
        }
    }

    @Test("a cancelled or expired sign-in gives no session")
    func deniedAndExpired() async throws {
        try await ServiceHarness.run { harness in
            harness.device.script(.denied, .expired)
            do { let value = try await harness.send(.POST, "v1/device/poll", json: ["device_code": "x"]).status; #expect(value == .forbidden) }
            do { let value = try await harness.send(.POST, "v1/device/poll", json: ["device_code": "x"]).status; #expect(value == .gone) }
            do { let value = try await harness.app.homerun.sessions.count(); #expect(value == 0) }
        }
    }

    @Test("before setup, sign-in answers 503 with what to do")
    func unconfigured() async throws {
        try await ServiceHarness.run(registered: false) { harness in
            let response = try await harness.send(.POST, "v1/device/start")
            #expect(response.status == .serviceUnavailable)
            #expect(response.body.string.contains("/setup"))
        }
    }

    @Test("the device endpoints are rate limited per address")
    func rateLimited() async throws {
        var limits = ServiceConfiguration.RateLimits()
        limits.deviceFlowPerMinute = 3
        try await ServiceHarness.run(limits: limits) { harness in
            var statuses: [HTTPStatus] = []
            for _ in 0..<4 { statuses.append(try await harness.send(.POST, "v1/device/start").status) }
            #expect(statuses == [.ok, .ok, .ok, .tooManyRequests])
        }
    }
}
