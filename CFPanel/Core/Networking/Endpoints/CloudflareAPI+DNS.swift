import Foundation

extension CloudflareAPI {
    func listDNSRecords(zoneID: String) async throws -> [DNSRecord] {
        try await fetchAll(.zone(zoneID, "dns_records"), .pages(of: 1000))
    }

    func createDNSRecord(zoneID: String, draft: DNSRecordDraft) async throws -> DNSRecord {
        try await send(.post, .zone(zoneID, "dns_records"), body: .json(draft.requestPayload))
    }

    func updateDNSRecord(zoneID: String, recordID: String, draft: DNSRecordDraft) async throws -> DNSRecord {
        try await send(.put, .zone(zoneID, "dns_records", recordID), body: .json(draft.requestPayload))
    }

    func deleteDNSRecord(zoneID: String, recordID: String) async throws {
        try await execute(.delete, .zone(zoneID, "dns_records", recordID))
    }

    // MARK: - Zone file

    func exportDNSRecords(zoneID: String) async throws -> String {
        let (data, _) = try await fetchData(.zone(zoneID, "dns_records", "export"))
        guard let text = String(data: data, encoding: .utf8) else {
            throw CloudflareAPIError.decoding
        }
        return text
    }

    func importDNSRecords(
        zoneID: String,
        fileName: String,
        fileData: Data,
        proxied: Bool
    ) async throws -> DNSImportResult {
        try await send(
            .post,
            .zone(zoneID, "dns_records", "import"),
            body: .multipart([
                MultipartField(name: "proxied", data: Data(String(proxied).utf8)),
                MultipartField(name: "file", data: fileData, fileName: fileName)
            ])
        )
    }

    // MARK: - Record discovery

    func triggerDNSScan(zoneID: String) async throws {
        try await execute(.post, .zone(zoneID, "dns_records", "scan", "trigger"))
    }

    func listScannedDNSRecords(zoneID: String) async throws -> [DNSRecord] {
        try await fetchList(.zone(zoneID, "dns_records", "scan", "review"))
    }

    func reviewScannedDNSRecords(zoneID: String, accepts: [JSONValue], rejects: [String]) async throws {
        let body: JSONValue = .object([
            "accepts": .array(accepts),
            "rejects": .array(rejects.map { .object(["id": .string($0)]) })
        ])
        try await execute(.post, .zone(zoneID, "dns_records", "scan", "review"), body: .json(body))
    }
}
