import Foundation

extension CloudflareAPI {
    // MARK: - R2

    func listR2Buckets(accountID: String) async throws -> [R2Bucket] {
        try await fetchAll(.account(accountID, "r2", "buckets"), .cursor(limit: 1000)) { (page: R2BucketPage) in
            page.buckets
        }
    }

    func fetchR2Bucket(accountID: String, bucketName: String) async throws -> R2Bucket {
        try await fetch(.account(accountID, "r2", "buckets", bucketName))
    }

    // MARK: - D1

    func listD1Databases(accountID: String) async throws -> [D1Database] {
        try await fetchAll(.account(accountID, "d1", "database"), .pages(of: 100))
    }

    func fetchD1Database(accountID: String, databaseID: String) async throws -> D1Database {
        try await fetch(.account(accountID, "d1", "database", databaseID))
    }

    // MARK: - Queues

    func listQueues(accountID: String) async throws -> [CloudflareQueue] {
        try await fetchAll(.account(accountID, "queues"), .pages(of: 100))
    }

    func fetchQueue(accountID: String, queueID: String) async throws -> CloudflareQueue {
        try await fetch(.account(accountID, "queues", queueID))
    }

    // MARK: - Vectorize

    func listVectorizeIndexes(accountID: String) async throws -> [VectorizeIndex] {
        try await fetchList(.account(accountID, "vectorize", "v2", "indexes"))
    }

    func fetchVectorizeIndex(accountID: String, indexName: String) async throws -> VectorizeIndex {
        try await fetch(.account(accountID, "vectorize", "v2", "indexes", indexName))
    }

    func listVectorizeMetadataIndexes(accountID: String, indexName: String) async throws -> [VectorizeMetadataIndex] {
        let response: VectorizeMetadataIndexList = try await fetch(
            .account(accountID, "vectorize", "v2", "indexes", indexName, "metadata_index", "list")
        )
        return response.metadataIndexes
    }

    // MARK: - Hyperdrive

    func listHyperdriveConfigs(accountID: String) async throws -> [HyperdriveConfig] {
        try await fetchAll(.account(accountID, "hyperdrive", "configs"), .pages(of: 100))
    }

    func fetchHyperdriveConfig(accountID: String, configID: String) async throws -> HyperdriveConfig {
        try await fetch(.account(accountID, "hyperdrive", "configs", configID))
    }
}
