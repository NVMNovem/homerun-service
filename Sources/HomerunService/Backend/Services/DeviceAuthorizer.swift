import Foundation

/// GitHub's device flow, seen from the service: start a sign-in, then ask whether it finished and
/// who signed in.
///
/// The user's access token stays inside the implementation: it is used once to learn the login and
/// then revoked. Only the login comes out.
public protocol DeviceAuthorizer: Sendable {

    func start(clientID: String) async throws -> DeviceAuthorization

    func poll(clientID: String, clientSecret: String?, deviceCode: String) async throws -> DevicePollOutcome
}

public struct DeviceAuthorization: Sendable, Equatable {
    public var deviceCode: String
    public var userCode: String
    public var verificationURI: String
    public var expiresIn: Int
    public var interval: Int

    public init(deviceCode: String, userCode: String, verificationURI: String, expiresIn: Int, interval: Int) {
        self.deviceCode = deviceCode
        self.userCode = userCode
        self.verificationURI = verificationURI
        self.expiresIn = expiresIn
        self.interval = interval
    }
}

public enum DevicePollOutcome: Sendable, Equatable {
    case pending
    case slowDown(interval: Int)
    case expired
    case denied
    case signedIn(login: String)
}
