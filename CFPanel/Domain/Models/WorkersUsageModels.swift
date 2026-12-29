import Foundation

nonisolated struct WorkersUsageSnapshot: Sendable {
    /// Daily request limit of the Workers Free plan.
    static let freeDailyRequests = 100_000

    let requestsToday: Int
    let requestsThisMonth: Int
    let errorsThisMonth: Int
    let subrequestsThisMonth: Int
    let cpuMillisecondsToday: Double
    let medianCPUMilliseconds: Double?

    init(usage: WorkersUsagePayload.Account) {
        let month = (usage.month ?? []).compactMap(\.sum)
        let today = (usage.today ?? []).compactMap(\.sum)

        requestsToday = today.reduce(0) { $0 + ($1.requests ?? 0) }
        requestsThisMonth = month.reduce(0) { $0 + ($1.requests ?? 0) }
        errorsThisMonth = month.reduce(0) { $0 + ($1.errors ?? 0) }
        subrequestsThisMonth = month.reduce(0) { $0 + ($1.subrequests ?? 0) }
        cpuMillisecondsToday = today.reduce(0) { $0 + ($1.cpuTimeUs ?? 0) } / 1_000
        medianCPUMilliseconds = usage.month?.first?.quantiles?.cpuTimeP50.map { $0 / 1_000 }
    }

    var remainingFreeRequests: Int {
        max(Self.freeDailyRequests - requestsToday, 0)
    }

    var freeRequestUsageRatio: Double {
        min(Double(requestsToday) / Double(Self.freeDailyRequests), 1)
    }

    var errorRate: Double? {
        requestsThisMonth > 0 ? Double(errorsThisMonth) / Double(requestsThisMonth) : nil
    }
}
