import Foundation

extension CloudflareAPI {
    func listKVNamespaces(accountID: String) async throws -> [KVNamespace] {
        try await fetchAll(.account(accountID, "storage", "kv", "namespaces"), .pages(of: 100))
    }

    func listKVKeys(
        accountID: String,
        namespaceID: String,
        limit: Int = 100,
        cursor: String? = nil
    ) async throws -> KVKeyPage {
        var query = [URLQueryItem(name: "limit", value: String(limit))]
        if let cursor {
            query.append(URLQueryItem(name: "cursor", value: cursor))
        }

        let envelope: CloudflareEnvelope<[KVKey]> = try await envelope(
            .get,
            namespace(accountID, namespaceID, "keys").setting(query: query)
        )
        return KVKeyPage(keys: envelope.result ?? [], nextCursor: envelope.resultInfo?.nextCursor)
    }

    // MARK: - Values

    /// Loads a value with its metadata. A metadata failure fails the whole call: saving an edit rewrites
    /// both, so an editor that opened without the metadata would silently erase it.
    func fetchKVValue(accountID: String, namespaceID: String, key: String) async throws -> KVValueSnapshot {
        async let metadata = fetchKVMetadata(accountID: accountID, namespaceID: namespaceID, key: key)
        async let value = fetchData(namespace(accountID, namespaceID, "values", key))

        let (data, response) = try await value
        return KVValueSnapshot(
            data: data,
            metadata: try await metadata,
            contentType: response.value(forHTTPHeaderField: "Content-Type"),
            expiration: response.value(forHTTPHeaderField: "expiration")
                .flatMap(TimeInterval.init)
                .map(Date.init(timeIntervalSince1970:))
        )
    }

    private func fetchKVMetadata(accountID: String, namespaceID: String, key: String) async throws -> JSONValue? {
        do {
            let envelope: CloudflareEnvelope<JSONValue> = try await envelope(
                .get,
                namespace(accountID, namespaceID, "metadata", key)
            )
            return envelope.result
        } catch CloudflareAPIError.httpStatus(404, _) {
            // The key has no metadata. If the key itself is gone, loading its value fails.
            return nil
        }
    }

    func writeKVValue(
        accountID: String,
        namespaceID: String,
        key: String,
        value: String,
        metadata: JSONValue?,
        expiration: KVExpiration?
    ) async throws {
        var endpoint = namespace(accountID, namespaceID, "values", key)
        if let expiration {
            endpoint = endpoint.setting(query: [expiration.queryItem])
        }

        let body: RequestBody
        if let metadata {
            body = .multipart([
                MultipartField(name: "value", data: Data(value.utf8)),
                MultipartField(
                    name: "metadata",
                    data: try JSONEncoder().encode(metadata),
                    mimeType: "application/json"
                )
            ])
        } else {
            body = .text(value)
        }
        try await execute(.put, endpoint, body: body)
    }

    func deleteKVValue(accountID: String, namespaceID: String, key: String) async throws {
        try await execute(.delete, namespace(accountID, namespaceID, "values", key))
    }

    // MARK: - Bulk

    func bulkWriteKVValues(
        accountID: String,
        namespaceID: String,
        entries: [KVBulkWriteEntry]
    ) async throws -> KVBulkResult {
        try await send(.put, namespace(accountID, namespaceID, "bulk"), body: .json(entries))
    }

    func bulkDeleteKVValues(accountID: String, namespaceID: String, keys: [String]) async throws -> KVBulkResult {
        try await send(.post, namespace(accountID, namespaceID, "bulk", "delete"), body: .json(keys))
    }

    private func namespace(_ accountID: String, _ namespaceID: String, _ segments: String...) -> Endpoint {
        Endpoint(["accounts", accountID, "storage", "kv", "namespaces", namespaceID] + segments)
    }
}
