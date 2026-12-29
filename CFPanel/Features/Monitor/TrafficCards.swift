import Charts
import SwiftUI

struct TrafficHealthCard: View {
    let health: TrafficHealthSnapshot?
    let isRefreshing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                Text("Request Health")
                    .font(.headline)

                Spacer(minLength: 0)

                if let health {
                    Text(health.totalRequests.compactAbbreviated)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }

            if isRefreshing && health == nil {
                ProgressView("Loading Request Health")
            } else if let health {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline) {
                        Image(systemName: health.errorRate > 0.05 ? "exclamationmark.triangle.fill" : "checkmark.seal.fill")
                            .foregroundStyle(health.errorRate > 0.05 ? .orange : .green)
                            .accessibilityHidden(true)
                        Text(health.errorRate, format: .percent.precision(.fractionLength(1)))
                            .font(.largeTitle.weight(.bold))
                            .foregroundStyle(health.errorRate > 0.05 ? .orange : .green)
                            .accessibilityLabel("Error rate")
                        Text("error rate")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    Text("\(health.totalRequests.compactAbbreviated) classified requests in the selected window")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                AdaptivePillRow {
                    StatPill(
                        title: "2xx",
                        value: health.successfulRequests.compactAbbreviated,
                        tint: .green,
                        systemImage: "checkmark.circle.fill"
                    )
                    StatPill(
                        title: "3xx",
                        value: health.redirectedRequests.compactAbbreviated,
                        tint: .blue,
                        systemImage: "arrow.triangle.turn.up.right.circle.fill"
                    )
                    StatPill(
                        title: "4xx",
                        value: health.clientErrorRequests.compactAbbreviated,
                        tint: .orange,
                        systemImage: "exclamationmark.triangle.fill"
                    )
                    StatPill(
                        title: "5xx",
                        value: health.serverErrorRequests.compactAbbreviated,
                        tint: .red,
                        systemImage: "xmark.octagon.fill"
                    )
                }

                if health.statusBreakdown.isEmpty == false {
                    Chart(health.statusBreakdown) { bucket in
                        BarMark(
                            x: .value("Requests", bucket.requests),
                            y: .value("Status", "\(bucket.code)")
                        )
                        .foregroundStyle(statusColor(for: bucket.code))
                        .accessibilityLabel(statusDescription(for: bucket.code))
                        .accessibilityValue(bucket.requests.formatted())
                        .cornerRadius(8)
                    }
                    .chartXAxis {
                        AxisMarks(position: .bottom)
                    }
                    .chartYAxis {
                        AxisMarks(position: .leading)
                    }
                    .frame(height: 220)
                }
            } else {
                Text("Status code analytics unavailable for this zone or token.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .surfaceCard()
    }

    private func statusColor(for code: Int) -> Color {
        switch code {
        case 200 ..< 300:
            .green
        case 300 ..< 400:
            .blue
        case 400 ..< 500:
            .orange
        case 500 ..< 600:
            .red
        default:
            .gray
        }
    }

    private func statusDescription(for code: Int) -> String {
        switch code {
        case 200 ..< 300:
            "Successful HTTP \(code)"
        case 300 ..< 400:
            "Redirect HTTP \(code)"
        case 400 ..< 500:
            "Client error HTTP \(code)"
        case 500 ..< 600:
            "Server error HTTP \(code)"
        default:
            "HTTP \(code)"
        }
    }
}

struct TrafficEfficiencyCard: View {
    let insights: TrafficInsightsSnapshot?
    let isRefreshing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                Text("Cache Efficiency")
                    .font(.headline)

                Spacer(minLength: 0)

                if let insights {
                    Text(insights.cachedRequests.compactAbbreviated)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }

            if isRefreshing && insights == nil {
                ProgressView("Loading Cache Analytics")
            } else if let insights {
                AdaptivePillRow {
                    StatPill(
                        title: "Req Cache",
                        value: insights.cacheHitRate.formatted(.percent.precision(.fractionLength(1))),
                        tint: insights.cacheHitRate > 0.5 ? .green : .orange
                    )
                    StatPill(
                        title: "Byte Cache",
                        value: insights.bandwidthCacheHitRate.formatted(.percent.precision(.fractionLength(1))),
                        tint: insights.bandwidthCacheHitRate > 0.5 ? .teal : .purple
                    )
                }

                ViewThatFits {
                    HStack(alignment: .top, spacing: 16) { donutCharts(for: insights) }
                    VStack(spacing: 16) { donutCharts(for: insights) }
                }

                AdaptivePillRow {
                    StatPill(title: "Visitors", value: insights.uniques.compactAbbreviated)
                    StatPill(title: "Page Views", value: insights.pageViews.compactAbbreviated)
                    StatPill(title: "Threats", value: insights.threats.compactAbbreviated)
                }
            } else {
                Text("Cache and audience analytics unavailable for this zone or token.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .surfaceCard()
    }

    @ViewBuilder
    private func donutCharts(for insights: TrafficInsightsSnapshot) -> some View {
        cacheDonutChart(
            title: "Requests",
            slices: [
                CacheSlice(label: "Cached", value: Double(insights.cachedRequests), tint: .green),
                CacheSlice(label: "Uncached", value: Double(insights.uncachedRequests), tint: .orange)
            ],
            centerValue: insights.cachedRequests.compactAbbreviated
        )
        cacheDonutChart(
            title: "Bandwidth",
            slices: [
                CacheSlice(label: "Cached", value: Double(insights.cachedBandwidth), tint: .teal),
                CacheSlice(label: "Uncached", value: Double(insights.uncachedBandwidth), tint: .purple)
            ],
            centerValue: insights.cachedBandwidth.bytesFormatted
        )
    }

    private func cacheDonutChart(title: LocalizedStringResource, slices: [CacheSlice], centerValue: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.subheadline.weight(.semibold))

            Chart(slices) { slice in
                SectorMark(
                    angle: .value("Value", slice.value),
                    innerRadius: .ratio(0.62),
                    angularInset: 2
                )
                .foregroundStyle(slice.tint)
                .cornerRadius(6)
            }
            .chartLegend(position: .bottom, spacing: 12)
            .frame(height: 170)
            .overlay {
                VStack(spacing: 2) {
                    Text("Cached")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(centerValue)
                        .font(.headline)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.75)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct TrafficProfileCard: View {
    let insights: TrafficInsightsSnapshot?
    let isRefreshing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                Text("Traffic Profile")
                    .font(.headline)

                Spacer(minLength: 0)

                if let insights {
                    Text(insights.uniques.compactAbbreviated)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }

            if isRefreshing && insights == nil {
                ProgressView("Loading Traffic Profile")
            } else if let insights {
                if insights.topCountries.isEmpty && insights.topContentTypes.isEmpty {
                    Text("No country or content-type breakdown available.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    bucketChart("Top Countries", buckets: insights.topCountries, tint: .blue)
                    bucketChart("Top Content Types", buckets: insights.topContentTypes, tint: .teal)
                }
            } else {
                Text("Traffic profile analytics unavailable for this zone or token.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .surfaceCard()
    }

    @ViewBuilder
    private func bucketChart(_ title: LocalizedStringResource, buckets: [TrafficBucket], tint: Color) -> some View {
        if buckets.isEmpty == false {
            VStack(alignment: .leading, spacing: 10) {
                Text(title)
                    .font(.subheadline.weight(.semibold))

                Chart(buckets) { bucket in
                    BarMark(
                        x: .value("Requests", bucket.requests),
                        y: .value("Name", bucket.title)
                    )
                    .foregroundStyle(tint.gradient)
                    .cornerRadius(8)
                }
                .chartYAxis {
                    AxisMarks(position: .leading)
                }
                .frame(height: 220)
            }
        }
    }
}

/// Pills side by side, or two per row where that is too narrow.
private struct AdaptivePillRow<Pills: View>: View {
    @ViewBuilder let pills: Pills

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { pills }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 2), spacing: 12) { pills }
        }
    }
}

private struct CacheSlice: Identifiable {
    let label: String
    let value: Double
    let tint: Color

    var id: String { label }
}
