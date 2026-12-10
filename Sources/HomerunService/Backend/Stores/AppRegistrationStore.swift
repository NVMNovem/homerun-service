import Foundation

/// Keeps the App created by the manifest flow in `app.json` (0600) in the data directory.
///
/// Owners who prefer their host's secret store configure the App through the environment instead
/// and never write this file; the security page explains both.
public actor AppRegistrationStore {

    private let file: JSONFile<AppRegistration>
    private var cached: AppRegistration?
    private var loaded = false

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
    }
}
