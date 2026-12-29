import SwiftUI

struct WorkersUsageCard: View {
    let usage: WorkersUsageSnapshot?
    let scriptCount: Int
    let message: String?
    let isRefreshing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                Text("Usage Overview")
                    .font(.headline)
                Spacer(minLength: 0)
                Text("\(scriptCount) scripts")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            if let usage {
                metrics(for: usage)
                requestBudget(for: usage)
            } else if isRefreshing {
                ProgressView("Loading Usage")
            } else {
                Text(message ?? "Workers usage is unavailable for the current token or account context.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .surfaceCard()
    }

    private func metrics(for usage: WorkersUsageSnapshot) -> some View {
        Grid(horizontalSpacing: 12, verticalSpacing: 12) {
            GridRow {
                metric(
                    "Requests Today",
                    value: usage.requestsToday.compactAbbreviated,
                    detail: "\(usage.remainingFreeRequests.compactAbbreviated) left",
                    tint: .blue
                )
                metric(
                    "Requests Month",
                    value: usage.requestsThisMonth.compactAbbreviated,
                    detail: "\(usage.errorsThisMonth.compactAbbreviated) errors",
                    tint: .orange
                )
            }
            GridRow {
                metric(
                    "CPU Today",
                    value: Self.duration(milliseconds: usage.cpuMillisecondsToday),
                    detail: usage.medianCPUMilliseconds.map { "p50 \(Self.duration(milliseconds: $0))" }
                        ?? "No latency sample",
                    tint: .green
                )
                metric(
                    "Subrequests",
                    value: usage.subrequestsThisMonth.compactAbbreviated,
                    detail: usage.errorRate.map { "Error rate \($0.formatted(.percent.precision(.fractionLength(1))))" }
                        ?? "No request sample",
                    tint: .teal
                )
            }
        }
    }

    private func requestBudget(for usage: WorkersUsageSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Free-tier request budget")
                Spacer(minLength: 0)
                Text("\(usage.requestsToday.compactAbbreviated) / \(WorkersUsageSnapshot.freeDailyRequests.compactAbbreviated)")
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)

            ProgressView(value: usage.freeRequestUsageRatio)
                .tint(usage.freeRequestUsageRatio > 0.85 ? .orange : .blue)
        }
    }

    private func metric(_ title: LocalizedStringResource, value: String, detail: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.title3.weight(.bold))
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(detail)
                .footnoteStyle()
                .lineLimit(2)
        }
        .insetCard()
    }

    /// Milliseconds below one second, and seconds above.
    static func duration(milliseconds: Double) -> String {
        milliseconds >= 1_000
            ? (milliseconds / 1_000).formatted(.number.precision(.fractionLength(0 ... 1))) + " s"
            : milliseconds.formatted(.number.precision(.fractionLength(0 ... 1))) + " ms"
    }
}
