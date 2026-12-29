import Foundation

extension CloudflareAPI {
    func verifyToken(accountID: String) async throws -> TokenVerification {
        try await fetch(.account(accountID, "tokens", "verify"))
    }

    func listAccounts() async throws -> [CloudflareAccount] {
        try await fetchAll(Endpoint(["accounts"]), .pages(of: 50))
    }

    /// Lists account audit log entries without `view` actions. Audit Logs v2 records every GET, so
    /// CFPanel's own reads would otherwise bury real changes.
    func listAuditLogs(
        accountID: String,
        since: Date,
        before: Date,
        zoneID: String?,
        limit: Int = 100
    ) async throws -> [AuditLogEntry] {
        var query = [
            URLQueryItem(name: "since", value: CloudflareDate.dateTimeString(from: since)),
            URLQueryItem(name: "before", value: CloudflareDate.dateTimeString(from: before)),
            URLQueryItem(name: "limit", value: String(limit)),
            URLQueryItem(name: "action_type.not", value: "view")
        ]
        if let zoneID {
            query.append(URLQueryItem(name: "zone_id", value: zoneID))
        }
        return try await fetchList(.account(accountID, "logs", "audit").setting(query: query))
    }
}
