import Foundation
import Vapor

/// Everything the service reads from its environment, read once at start-up.
///
/// | Variable | Meaning |
/// |---|---|
/// | `HOMERUN_PUBLIC_URL` | The HTTPS address GitHub and the Macs reach the service at. Required. |
/// | `HOMERUN_DATA_DIR` | Where sessions, the App registration and the audit log are kept (default `/data`). |
/// | `HOMERUN_SETUP_CODE` | The code that unlocks `/setup` before an App exists. Generated and logged when unset. |
/// | `HOMERUN_PUBLIC_APP` | `true` creates a public App that any account can install: for a shared instance such as Novem's. |
/// | `GITHUB_URL` / `GITHUB_API_URL` | For GitHub Enterprise Server; default github.com. |
/// | `GITHUB_APP_ID`, `GITHUB_PRIVATE_KEY(_PATH)`, `GITHUB_WEBHOOK_SECRET`, `GITHUB_CLIENT_ID` | An existing App, instead of the manifest flow. |
public struct ServiceConfiguration: Sendable {

    public var publicURL: URL
    public var dataDirectory: URL
    public var setupCode: String?
    /// Whether the App the setup page creates can be installed by any account (a shared instance)
    /// or only by its owner (a self-hosted one).
    public var publicApp = false
    public var gitHubURL: URL
    public var gitHubAPIURL: URL
    /// How long a Mac's session stays valid without being used.
    public var sessionLifetime: TimeInterval = 30 * 24 * 3600
    /// How long an admin decision is reused before GitHub is asked again.
    public var adminCacheLifetime: TimeInterval = 60
    public var limits = RateLimits()

    public struct RateLimits: Sendable {
        /// Device-flow calls per client address per minute.
        public var deviceFlowPerMinute = 20
        /// API calls per session per minute.
        public var apiPerMinute = 240
        /// Runner configurations minted per session per minute.
        public var mintsPerMinute = 30
        public init() {}
    }

    public init(
        publicURL: URL, dataDirectory: URL, setupCode: String? = nil,
        gitHubURL: URL = URL(string: "https://github.com")!, gitHubAPIURL: URL = URL(string: "https://api.github.com")!
    ) {
        self.publicURL = publicURL
        self.dataDirectory = dataDirectory
        self.setupCode = setupCode
        self.gitHubURL = gitHubURL
        self.gitHubAPIURL = gitHubAPIURL
    }

    /// Reads the environment. A missing or non-HTTPS public URL stops the start-up: GitHub would
    /// refuse the manifest, and sessions would cross the network in the clear.
    public static func fromEnvironment() throws -> ServiceConfiguration {
        guard let raw = Environment.get("HOMERUN_PUBLIC_URL"), let url = URL(string: raw), url.host != nil else {
            throw Abort(.internalServerError, reason: "Set HOMERUN_PUBLIC_URL to the service's public HTTPS address.")
        }
        let isLocal = ["localhost", "127.0.0.1"].contains(url.host ?? "")
        guard url.scheme == "https" || isLocal else {
            throw Abort(.internalServerError, reason: "HOMERUN_PUBLIC_URL must be https.")
        }
        var configuration = ServiceConfiguration(
            publicURL: url,
            dataDirectory: URL(fileURLWithPath: Environment.get("HOMERUN_DATA_DIR") ?? "/data", isDirectory: true),
            setupCode: Environment.get("HOMERUN_SETUP_CODE")
        )
        configuration.publicApp = Environment.get("HOMERUN_PUBLIC_APP")?.lowercased() == "true"
        if let value = Environment.get("GITHUB_URL"), let url = URL(string: value) { configuration.gitHubURL = url }
        if let value = Environment.get("GITHUB_API_URL"), let url = URL(string: value) { configuration.gitHubAPIURL = url }
        return configuration
    }

    /// `publicURL` + `path`.
    public func url(_ path: String) -> URL {
        var base = publicURL.absoluteString
        while base.hasSuffix("/") { base.removeLast() }
        return URL(string: base + path)!
    }
}
