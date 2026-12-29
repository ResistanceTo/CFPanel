import Foundation

extension CloudflareAPI {
    // MARK: - Routing

    func fetchEmailRoutingSettings(zoneID: String) async throws -> EmailRoutingSettings {
        try await fetch(.zone(zoneID, "email", "routing"))
    }

    func fetchEmailRoutingDNS(zoneID: String) async throws -> EmailRoutingDNSStatus {
        try await fetch(.zone(zoneID, "email", "routing", "dns"))
    }

    /// Turns Email Routing on. Cloudflare adds and locks the MX and SPF records it needs.
    func enableEmailRouting(zoneID: String) async throws -> EmailRoutingSettings {
        try await send(.post, .zone(zoneID, "email", "routing", "dns"))
    }

    func listEmailRoutingRules(zoneID: String) async throws -> [EmailRoutingRule] {
        try await fetchAll(.zone(zoneID, "email", "routing", "rules"), .pages(of: 50))
    }

    func fetchEmailRoutingCatchAll(zoneID: String) async throws -> EmailRoutingRule? {
        do {
            return try await fetch(.zone(zoneID, "email", "routing", "rules", "catch_all"))
        } catch CloudflareAPIError.httpStatus(404, _) {
            return nil
        }
    }

    func updateEmailRoutingCatchAll(zoneID: String, destination: String) async throws -> EmailRoutingRule {
        try await send(
            .put,
            .zone(zoneID, "email", "routing", "rules", "catch_all"),
            body: .json(EmailCatchAllRequest(destination: destination))
        )
    }

    func listEmailDestinationAddresses(accountID: String) async throws -> [EmailDestinationAddress] {
        try await fetchAll(.account(accountID, "email", "routing", "addresses"), .pages(of: 50))
    }

    func createEmailDestinationAddress(accountID: String, email: String) async throws -> EmailDestinationAddress {
        try await send(.post, .account(accountID, "email", "routing", "addresses"), body: .json(["email": email]))
    }

    // MARK: - Sending

    func listEmailSendingSubdomains(zoneID: String) async throws -> [EmailSendingSubdomain] {
        try await fetchList(.zone(zoneID, "email", "sending", "subdomains"))
    }

    func fetchEmailSendingDNSRecords(zoneID: String, subdomainID: String) async throws -> [EmailDNSRecord] {
        try await fetchList(.zone(zoneID, "email", "sending", "subdomains", subdomainID, "dns"))
    }
}

nonisolated private struct EmailCatchAllRequest: Encodable, Sendable {
    nonisolated struct Action: Encodable, Sendable {
        let type = "forward"
        let value: [String]
    }

    nonisolated struct Matcher: Encodable, Sendable {
        let type = "all"
    }

    let actions: [Action]
    let enabled = true
    let matchers = [Matcher()]
    let name = "Catch all"

    init(destination: String) {
        actions = [Action(value: [destination])]
    }
}
