import Foundation

nonisolated enum DashboardTimeRange: String, CaseIterable, Identifiable, Sendable {
    case last24Hours
    case last7Days
    case last30Days

    var id: String { rawValue }

    var title: String {
        switch self {
        case .last24Hours: "24H"
        case .last7Days: "7D"
        case .last30Days: "30D"
        }
    }

    var usesHourlyBuckets: Bool {
        self == .last24Hours
    }

    func start(before end: Date) -> Date {
        let days = switch self {
        case .last24Hours: 1
        case .last7Days: 7
        case .last30Days: 30
        }
        return end.addingTimeInterval(TimeInterval(-days * 86_400))
    }
}

nonisolated enum DashboardTrendMetric: String, CaseIterable, Identifiable, Sendable {
    case requests
    case bandwidth

    var id: String { rawValue }

    var title: String {
        switch self {
        case .requests: "Requests"
        case .bandwidth: "Bandwidth"
        }
    }
}

nonisolated struct DashboardSnapshot: Equatable, Sendable {
    let totalRequests: Int
    let totalBandwidth: Int64
    let timeseries: [TrafficPoint]
    let insights: TrafficInsightsSnapshot?

    static let empty = DashboardSnapshot(totalRequests: 0, totalBandwidth: 0, timeseries: [], insights: nil)

    var health: TrafficHealthSnapshot? {
        insights?.health
    }
}

nonisolated struct TrafficPoint: Identifiable, Equatable, Sendable {
    let timestamp: Date
    let requests: Int
    let bandwidth: Int64

    var id: Date { timestamp }
}

nonisolated struct TrafficHealthSnapshot: Equatable, Sendable {
    let successfulRequests: Int
    let redirectedRequests: Int
    let clientErrorRequests: Int
    let serverErrorRequests: Int
    let totalBytes: Int64
    let statusBreakdown: [HTTPStatusBucket]

    var totalRequests: Int {
        successfulRequests + redirectedRequests + clientErrorRequests + serverErrorRequests
    }

    var errorRate: Double {
        let total = totalRequests
        guard total > 0 else { return 0 }
        return Double(clientErrorRequests + serverErrorRequests) / Double(total)
    }
}

nonisolated struct TrafficInsightsSnapshot: Equatable, Sendable {
    let cachedRequests: Int
    let cachedBandwidth: Int64
    let threats: Int
    let pageViews: Int
    let uniques: Int
    let health: TrafficHealthSnapshot
    let topCountries: [TrafficBucket]
    let topContentTypes: [TrafficBucket]

    var uncachedRequests: Int {
        max(health.totalRequests - cachedRequests, 0)
    }

    var uncachedBandwidth: Int64 {
        max(health.totalBytes - cachedBandwidth, 0)
    }

    var cacheHitRate: Double {
        let total = health.totalRequests
        guard total > 0 else { return 0 }
        return Double(cachedRequests) / Double(total)
    }

    var bandwidthCacheHitRate: Double {
        let total = health.totalBytes
        guard total > 0 else { return 0 }
        return Double(cachedBandwidth) / Double(total)
    }
}

nonisolated struct HTTPStatusBucket: Identifiable, Equatable, Sendable {
    let code: Int
    let requests: Int

    var id: Int { code }
}

/// Requests from one country or for one content type.
nonisolated struct TrafficBucket: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let requests: Int
}

// MARK: - Mapping

extension DashboardSnapshot {
    /// Nil when the zone has no traffic in the requested range.
    nonisolated init?(traffic zone: ZoneTrafficPayload.Zone) {
        guard zone.series.isEmpty == false else { return nil }

        let points = zone.series
            .map {
                TrafficPoint(
                    timestamp: $0.dimensions.timeslot,
                    requests: $0.sum.requests ?? 0,
                    bandwidth: $0.sum.bytes ?? 0
                )
            }
            .sorted { $0.timestamp < $1.timestamp }
        let totals = zone.totals.first

        self.init(
            totalRequests: totals?.sum.requests ?? points.reduce(0) { $0 + $1.requests },
            totalBandwidth: totals?.sum.bytes ?? points.reduce(0) { $0 + $1.bandwidth },
            timeseries: points,
            insights: totals.flatMap(TrafficInsightsSnapshot.init(totals:))
        )
    }
}

extension TrafficInsightsSnapshot {
    /// Nil when Cloudflare returned no status codes, which means the plan has no detailed analytics.
    nonisolated init?(totals: ZoneTrafficPayload.Totals) {
        let sum = totals.sum
        let statuses = (sum.responseStatusMap ?? [])
            .filter { $0.edgeResponseStatus > 0 && $0.requests > 0 }
            .map { HTTPStatusBucket(code: $0.edgeResponseStatus, requests: $0.requests) }
            .sorted { ($1.requests, $0.code) < ($0.requests, $1.code) }
        guard statuses.isEmpty == false else { return nil }

        func requests(in codes: Range<Int>) -> Int {
            statuses.lazy.filter { codes.contains($0.code) }.reduce(0) { $0 + $1.requests }
        }

        self.init(
            cachedRequests: sum.cachedRequests ?? 0,
            cachedBandwidth: sum.cachedBytes ?? 0,
            threats: sum.threats ?? 0,
            pageViews: sum.pageViews ?? 0,
            uniques: totals.uniq?.uniques ?? 0,
            health: TrafficHealthSnapshot(
                successfulRequests: requests(in: 200 ..< 300),
                redirectedRequests: requests(in: 300 ..< 400),
                clientErrorRequests: requests(in: 400 ..< 500),
                serverErrorRequests: requests(in: 500 ..< 600),
                totalBytes: sum.bytes ?? 0,
                statusBreakdown: Array(statuses.prefix(6))
            ),
            topCountries: Array(
                (sum.countryMap ?? [])
                    .filter { $0.requests > 0 }
                    .sorted { ($1.requests, $0.clientCountryName) < ($0.requests, $1.clientCountryName) }
                    .prefix(5)
                    .map { TrafficBucket(id: $0.clientCountryName, title: Self.countryTitle($0.clientCountryName), requests: $0.requests) }
            ),
            topContentTypes: Array(
                (sum.contentTypeMap ?? [])
                    .filter { $0.requests > 0 }
                    .sorted { ($1.requests, $0.edgeResponseContentTypeName) < ($0.requests, $1.edgeResponseContentTypeName) }
                    .prefix(5)
                    .map {
                        TrafficBucket(
                            id: $0.edgeResponseContentTypeName,
                            title: $0.edgeResponseContentTypeName.nonEmpty ?? "Unknown",
                            requests: $0.requests
                        )
                    }
            )
        )
    }

    nonisolated private static func countryTitle(_ code: String) -> String {
        Locale.current.localizedString(forRegionCode: code) ?? code
    }
}
