import Testing

@testable import HomerunService

@Suite("Runner targets")
struct RunnerTargetTests {

    @Test("plain logins and repository names pass", arguments: [("funico-nv", nil), ("vdk", "app.ios"), ("A1", "x_y-z")] as [(String, String?)])
    func valid(owner: String, repository: String?) throws {
        _ = try RunnerTarget(owner: owner, repository: repository).validated()
    }

    @Test("anything that could change a path is refused",
          arguments: [("a/b", nil), ("-x", nil), ("", nil), ("ok", ".."), ("ok", "a/b"), ("ok", "a b"), ("é", nil)] as [(String, String?)])
    func invalid(owner: String, repository: String?) {
        #expect(throws: (any Error).self) { try RunnerTarget(owner: owner, repository: repository).validated() }
    }

    @Test("scope: an account is its organisation's runners, a repository its own")
    func scope() {
        #expect(RunnerTarget(owner: "o").scope == .organization("o"))
        #expect(RunnerTarget(owner: "o", repository: "r").scope == .repository("o/r"))
    }
}
