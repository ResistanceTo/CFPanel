import Foundation

extension CloudflareAPI {
    /// Loads traffic totals and the trend for one zone. Nil when the zone has no data in the range.
    func fetchTraffic(
        zoneID: String,
        range: DashboardTimeRange,
        now: Date = Date()
    ) async throws -> DashboardSnapshot? {
        let since = range.start(before: now)
        let formatTimeslot = range.usesHourlyBuckets ? CloudflareDate.dateTimeString : CloudflareDate.dayString

        let payload: ZoneTrafficPayload = try await graphQL(
            Self.trafficQuery(for: range),
            variables: [
                "zoneTag": zoneID,
                "since": formatTimeslot(since),
                "until": formatTimeslot(now)
            ]
        )
        return payload.viewer.zones.first.flatMap(DashboardSnapshot.init(traffic:))
    }

    func fetchWorkersUsage(accountID: String, now: Date = Date()) async throws -> WorkersUsageSnapshot {
        // Cloudflare resets the daily request quota at midnight UTC.
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let today = calendar.startOfDay(for: now)
        let month = calendar.dateInterval(of: .month, for: now)?.start ?? today

        let payload: WorkersUsagePayload = try await graphQL(
            Self.workersUsageQuery,
            variables: [
                "accountTag": accountID,
                "monthStart": CloudflareDate.dateTimeString(from: month),
                "todayStart": CloudflareDate.dateTimeString(from: today),
                "now": CloudflareDate.dateTimeString(from: now)
            ]
        )
        guard let account = payload.viewer.accounts.first else {
            throw CloudflareAPIError.graphQL("Workers usage is unavailable for this account.")
        }
        return WorkersUsageSnapshot(usage: account)
    }

    private static func trafficQuery(for range: DashboardTimeRange) -> String {
        let dataset = range.usesHourlyBuckets ? "httpRequests1hGroups" : "httpRequests1dGroups"
        let timeslot = range.usesHourlyBuckets ? "datetime" : "date"

        return """
        query ZoneTraffic($zoneTag: string, $since: string, $until: string) {
          viewer {
            zones(filter: { zoneTag: $zoneTag }) {
              totals: \(dataset)(limit: 10000, filter: { \(timeslot)_geq: $since, \(timeslot)_lt: $until }) {
                uniq { uniques }
                sum {
                  requests
                  bytes
                  cachedBytes
                  cachedRequests
                  threats
                  pageViews
                  responseStatusMap { edgeResponseStatus requests }
                  countryMap { clientCountryName requests bytes threats }
                  contentTypeMap { edgeResponseContentTypeName requests bytes }
                }
              }
              series: \(dataset)(
                orderBy: [\(timeslot)_ASC],
                limit: 10000,
                filter: { \(timeslot)_geq: $since, \(timeslot)_lt: $until }
              ) {
                sum { requests bytes }
                dimensions { timeslot: \(timeslot) }
              }
            }
          }
        }
        """
    }

    private static let workersUsageQuery = """
    query WorkersUsage($accountTag: string!, $monthStart: Time!, $todayStart: Time!, $now: Time!) {
      viewer {
        accounts(filter: { accountTag: $accountTag }) {
          month: workersInvocationsAdaptive(
            limit: 10000,
            filter: { datetime_geq: $monthStart, datetime_leq: $now }
          ) {
            sum { requests errors subrequests cpuTimeUs }
            quantiles { cpuTimeP50 }
          }
          today: workersInvocationsAdaptive(
            limit: 10000,
            filter: { datetime_geq: $todayStart, datetime_leq: $now }
          ) {
            sum { requests cpuTimeUs }
          }
        }
      }
    }
    """
}
