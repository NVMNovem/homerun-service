import Foundation

/// The name the setup page proposes for a new GitHub App.
///
/// GitHub App names are unique across GitHub and may not match an existing account, so plain
/// "Homerun" is refused (the `homerun` account holds it). Naming the App after its owner is
/// unique enough and says whose runners it serves.
enum AppName {

    /// The longest name GitHub accepts for an App.
    static let maximumLength = 34

    static let prefix = "Homerun for "

    /// "Homerun for <organisation>", shortened to fit; nil without an organisation, because
    /// the setup page cannot know the login of a personal account.
    static func suggested(organization: String?) -> String? {
        guard let organization = organization?.trimmingCharacters(in: .whitespaces), !organization.isEmpty else { return nil }
        return prefix + organization.prefix(maximumLength - prefix.count)
    }

    /// The name to create when the form left it empty: the suggestion, or "Homerun" with a short
    /// random suffix for a personal account.
    static func fallback(organization: String?) -> String {
        suggested(organization: organization) ?? "Homerun runners \(String(UInt16.random(in: .min ... .max), radix: 16))"
    }
}
