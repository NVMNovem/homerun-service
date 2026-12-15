import Testing

@testable import HomerunService

@Suite("App registration")
struct AppRegistrationTests {

    @Test("its secrets never show up in descriptions or dumps")
    func redacts() {
        let registration = AppRegistration(appID: 1, slug: "homerun", clientID: "Iv1.x", clientSecret: "client-secret",
                                           webhookSecret: "hook-secret", privateKeyPEM: "-----BEGIN KEY-----secret-key")
        var dumped = ""
        dump(registration, to: &dumped)
        for text in ["\(registration)", String(reflecting: registration), dumped] {
            for secret in ["client-secret", "hook-secret", "secret-key"] { #expect(!text.contains(secret)) }
        }
    }
}
