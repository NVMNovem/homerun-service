import Foundation
import GitHubAccessModels

/// The GitHub App this service runs as: what the manifest flow hands over once, or what the owner
/// configured through the environment.
///
/// Its secrets never appear in `description`, `debugDescription` or reflection.
public struct AppRegistration: Codable, Sendable, Equatable {

    public var appID: Int64
    public var slug: String
    public var clientID: String
    public var clientSecret: String?
    public var webhookSecret: String?
    public var privateKeyPEM: String
    public var ownerLogin: String?
    public var createdAt: Date

    public init(
        appID: Int64, slug: String, clientID: String, clientSecret: String? = nil, webhookSecret: String? = nil,
        privateKeyPEM: String, ownerLogin: String? = nil, createdAt: Date = Date()
    ) {
        self.appID = appID
        self.slug = slug
        self.clientID = clientID
        self.clientSecret = clientSecret
        self.webhookSecret = webhookSecret
        self.privateKeyPEM = privateKeyPEM
        self.ownerLogin = ownerLogin
        self.createdAt = createdAt
    }

    public init(_ conversion: GitHubAppManifestConversion, now: Date = Date()) {
        self.init(
            appID: conversion.id, slug: conversion.slug, clientID: conversion.clientID, clientSecret: conversion.clientSecret,
            webhookSecret: conversion.webhookSecret, privateKeyPEM: conversion.pem, ownerLogin: conversion.owner?.login, createdAt: now
        )
    }

    /// Where an owner installs the App.
    public func installURL(gitHubURL: URL) -> URL {
        gitHubURL.appendingPathComponent("apps").appendingPathComponent(slug).appendingPathComponent("installations/new")
    }
}

extension AppRegistration: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    public var description: String { "AppRegistration(appID: \(appID), slug: \(slug), secrets: <redacted>)" }
    public var debugDescription: String { description }
    public var customMirror: Mirror { Mirror(self, children: ["appID": appID, "slug": slug]) }
}
