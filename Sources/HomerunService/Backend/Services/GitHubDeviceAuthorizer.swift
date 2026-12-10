import Foundation
import Vapor

/// ``DeviceAuthorizer`` against github.com (or a GitHub Enterprise Server).
///
/// The App must have *Enable Device Flow* ticked in its settings; the manifest cannot set it, so
/// the setup page says so.
public struct GitHubDeviceAuthorizer: DeviceAuthorizer {

    private let client: any Client
    private let gitHubURL: URL
    private let apiURL: URL
    private let userAgent: String

    public init(client: any Client, gitHubURL: URL, apiURL: URL, userAgent: String = "homerun-service") {
        self.client = client
        self.gitHubURL = gitHubURL
        self.apiURL = apiURL
        self.userAgent = userAgent
    }

    private func url(_ base: URL, _ path: String) -> URI {
        var string = base.absoluteString
        while string.hasSuffix("/") { string.removeLast() }
        return URI(string: string + path)
    }

    private var headers: HTTPHeaders {
        ["Accept": "application/json", "User-Agent": userAgent]
    }

    public func start(clientID: String) async throws -> DeviceAuthorization {
        struct Body: Content { var client_id: String }
        struct Reply: Content { var device_code: String; var user_code: String; var verification_uri: String; var expires_in: Int; var interval: Int }
        let response = try await client.post(url(gitHubURL, "/login/device/code"), headers: headers) { request in
            try request.content.encode(Body(client_id: clientID), as: .urlEncodedForm)
        }
        guard response.status == .ok, let reply = try? response.content.decode(Reply.self) else {
            // GitHub answers 200 with an error body when the App has no device flow enabled.
            throw Abort(.badGateway, reason: "GitHub did not start the sign-in. Is Device Flow enabled in the App's settings?")
        }
        return DeviceAuthorization(
            deviceCode: reply.device_code, userCode: reply.user_code, verificationURI: reply.verification_uri,
            expiresIn: reply.expires_in, interval: reply.interval
        )
    }

    public func poll(clientID: String, clientSecret: String?, deviceCode: String) async throws -> DevicePollOutcome {
        struct Body: Content { var client_id: String; var device_code: String; var grant_type: String }
        struct Reply: Content { var access_token: String?; var error: String?; var interval: Int? }
        let response = try await client.post(url(gitHubURL, "/login/oauth/access_token"), headers: headers) { request in
            try request.content.encode(
                Body(client_id: clientID, device_code: deviceCode, grant_type: "urn:ietf:params:oauth:grant-type:device_code"),
                as: .urlEncodedForm
            )
        }
        guard response.status == .ok, let reply = try? response.content.decode(Reply.self) else {
            throw Abort(.badGateway, reason: "GitHub did not answer the sign-in poll.")
        }
        guard let token = reply.access_token else {
            switch reply.error {
            case "authorization_pending": return .pending
            case "slow_down": return .slowDown(interval: reply.interval ?? 10)
            case "expired_token": return .expired
            case "access_denied": return .denied
            default: throw Abort(.badGateway, reason: "GitHub refused the sign-in.")
            }
        }
        let login = try await login(token: token)
        await revoke(token: token, clientID: clientID, clientSecret: clientSecret)
        return .signedIn(login: login)
    }

    private func login(token: String) async throws -> String {
        struct User: Content { var login: String }
        var headers = self.headers
        headers.bearerAuthorization = .init(token: token)
        headers.replaceOrAdd(name: .accept, value: "application/vnd.github+json")
        let response = try await client.get(url(apiURL, "/user"), headers: headers)
        guard response.status == .ok, let user = try? response.content.decode(User.self) else {
            throw Abort(.badGateway, reason: "GitHub did not say who signed in.")
        }
        return user.login
    }

    /// The token was needed once. Revoking it means a leak of this process's memory later finds nothing useful.
    private func revoke(token: String, clientID: String, clientSecret: String?) async {
        guard let clientSecret else { return }
        struct Body: Content { var access_token: String }
        var headers = self.headers
        headers.basicAuthorization = .init(username: clientID, password: clientSecret)
        headers.replaceOrAdd(name: .accept, value: "application/vnd.github+json")
        _ = try? await client.send(.DELETE, headers: headers, to: url(apiURL, "/applications/\(clientID)/token")) { request in
            try request.content.encode(Body(access_token: token))
        }
    }
}
