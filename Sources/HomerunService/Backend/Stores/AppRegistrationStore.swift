import Foundation

/// Keeps the App created by the manifest flow in `app.json` (0600) in the data directory.
///
/// Owners who prefer their host's secret store configure the App through the environment instead
/// and never write this file; the security page explains both.
public actor AppRegistrationStore {

    private let file: JSONFile<AppRegistration>
    private var cached: AppRegistration?
    private var loaded = false
    private var fromEnvironment = false

    public init(directory: URL) {
        self.file = JSONFile(url: directory.appendingPathComponent("app.json"))
    }

    public func current() throws -> AppRegistration? {
        if !loaded {
            cached = try file.read()
            loaded = true
        }
        return cached
    }

    /// Saves the registration, unless one exists: a second manifest redirect must not replace the App.
    @discardableResult
    public func saveIfAbsent(_ registration: AppRegistration) throws -> Bool {
        guard try current() == nil else { return false }
        try file.write(registration)
        cached = registration
        return true
    }

    /// Uses a registration from the environment without writing it to disk.
    public func useWithoutSaving(_ registration: AppRegistration) {
        cached = registration
        loaded = true
        fromEnvironment = true
    }

    /// Follows a rename on GitHub: the slug is only what install links are built from, so the App
    /// keeps working, but links would point at the old name. Returns whether it changed.
    @discardableResult
    public func updateSlug(_ slug: String) throws -> Bool {
        guard var registration = try current(), registration.slug != slug, !slug.isEmpty else { return false }
        registration.slug = slug
        if !fromEnvironment { try file.write(registration) }
        cached = registration
        return true
    }
}
