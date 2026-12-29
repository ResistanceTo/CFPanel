import Charts
import SwiftUI

struct TrafficAnalyticsView: View {
    @Environment(DashboardViewModel.self) private var dashboard
    @AppStorage("dashboard_range") private var range = DashboardTimeRange.last24Hours
    @AppStorage("dashboard_trend_metric") private var metric = DashboardTrendMetric.requests

    var body: some View {
        let snapshot = dashboard.snapshot(for: range)

        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                controlCard
                FailureLabel(message: dashboard.loadFailure(for: range))
                TrafficTrendCard(
                    points: snapshot?.timeseries ?? [],
                    range: range,
                    metric: metric,
                    isRefreshing: dashboard.isRefreshing
                )
                TrafficHealthCard(health: snapshot?.health, isRefreshing: dashboard.isRefreshing)
            }
            .padding(20)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Traffic Analytics")
        .loadsTraffic(for: range)
    }

    private var controlCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Analytics Controls")
                .font(.headline)
            Text("Filters stay here so the top-level Monitor view remains a compact summary page.")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 10) {
                TrafficRangePicker(range: $range)

                Picker("Metric", selection: $metric) {
                    ForEach(DashboardTrendMetric.allCases) { metric in
                        Text(metric.title).tag(metric)
                    }
                }
                .pickerStyle(.segmented)
            }
        }
        .surfaceCard()
    }
}

struct TrafficPerformanceView: View {
    @Environment(DashboardViewModel.self) private var dashboard
    @AppStorage("dashboard_range") private var range = DashboardTimeRange.last24Hours

    var body: some View {
        let insights = dashboard.snapshot(for: range)?.insights

        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                controlCard
                FailureLabel(message: dashboard.loadFailure(for: range))
                TrafficEfficiencyCard(insights: insights, isRefreshing: dashboard.isRefreshing)
                TrafficProfileCard(insights: insights, isRefreshing: dashboard.isRefreshing)
            }
            .padding(20)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Performance")
        .loadsTraffic(for: range)
    }

    private var controlCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Performance Window")
                .font(.headline)
            Text("Use the same analytics range here to inspect cache efficiency and content distribution without opening the traffic trend page.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            TrafficRangePicker(range: $range)
        }
        .surfaceCard()
    }
}

private struct TrafficRangePicker: View {
    @Binding var range: DashboardTimeRange

    var body: some View {
        Picker("Range", selection: $range) {
            ForEach(DashboardTimeRange.allCases) { range in
                Text(range.title).tag(range)
            }
        }
        .pickerStyle(.segmented)
    }
}

/// Requests or bandwidth over time, with the peak marked and a value for the selected moment.
private struct TrafficTrendCard: View {
    let points: [TrafficPoint]
    let range: DashboardTimeRange
    let metric: DashboardTrendMetric
    let isRefreshing: Bool

    @State private var selectedDate: Date?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Traffic Trend")
                    .font(.headline)
                Text(range.usesHourlyBuckets ? "Hourly trend for the active zone." : "Daily trend for the active zone.")
                    .footnoteStyle()
            }

            if let peak = points.max(by: { value(of: $0) < value(of: $1) }) {
                HStack(spacing: 12) {
                    StatPill(title: "Peak", value: formatted(value(of: peak)), tint: tint)
                    StatPill(title: "Average", value: formatted(average))
                    StatPill(title: "Window", value: range.title)
                }
                chart(peak: peak)
            } else if isRefreshing {
                ProgressView("Loading Analytics")
                    .frame(maxWidth: .infinity, minHeight: 280)
            } else {
                ContentUnavailableView("No Analytics Yet", systemImage: "chart.xyaxis.line")
            }
        }
        .surfaceCard()
    }

    private func chart(peak: TrafficPoint) -> some View {
        // Looked up once per update, not once per point.
        let selection = selectedPoint

        return Chart {
            ForEach(points) { point in
                AreaMark(x: .value("Time", point.timestamp), y: .value(metric.title, value(of: point)))
                    .foregroundStyle(tint.opacity(0.16))
                    .interpolationMethod(.catmullRom)

                LineMark(x: .value("Time", point.timestamp), y: .value(metric.title, value(of: point)))
                    .foregroundStyle(tint)
                    .interpolationMethod(.catmullRom)
                    .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
            }

            PointMark(x: .value("Time", peak.timestamp), y: .value(metric.title, value(of: peak)))
                .foregroundStyle(tint)
                .symbolSize(60)
                .annotation(position: .top) {
                    Text(formatted(value(of: peak)))
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.background, in: .capsule)
                }

            if let selection {
                RuleMark(x: .value("Selected", selection.timestamp))
                    .foregroundStyle(.secondary.opacity(0.5))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    .annotation(position: .top, alignment: .leading) {
                        selectionLabel(for: selection)
                    }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading) { mark in
                AxisGridLine()
                AxisValueLabel {
                    if let value = mark.as(Double.self) {
                        Text(formatted(value))
                    }
                }
            }
        }
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: range.usesHourlyBuckets ? 6 : 7)) { mark in
                AxisGridLine()
                AxisTick()
                AxisValueLabel {
                    if let date = mark.as(Date.self) {
                        Text(label(for: date))
                    }
                }
            }
        }
        .chartXSelection(value: $selectedDate)
        .frame(height: 280)
        .animation(.snappy, value: metric)
    }

    private func selectionLabel(for point: TrafficPoint) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label(for: point.timestamp))
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(formatted(value(of: point)))
                .font(.caption.weight(.semibold))
                .contentTransition(.numericText())
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(.regularMaterial, in: .rect(cornerRadius: 8))
    }

    private var tint: Color {
        metric == .requests ? .blue : .teal
    }

    private var selectedPoint: TrafficPoint? {
        guard let selectedDate else { return nil }
        return points.min {
            abs($0.timestamp.timeIntervalSince(selectedDate)) < abs($1.timestamp.timeIntervalSince(selectedDate))
        }
    }

    private var average: Double {
        points.map(value).reduce(0, +) / Double(max(points.count, 1))
    }

    private func value(of point: TrafficPoint) -> Double {
        switch metric {
        case .requests: Double(point.requests)
        case .bandwidth: Double(point.bandwidth)
        }
    }

    private func formatted(_ value: Double) -> String {
        switch metric {
        case .requests: Int64(value.rounded()).compactAbbreviated
        case .bandwidth: Int64(value).bytesFormatted
        }
    }

    /// Daily buckets are days in UTC, so formatting them in the device's time zone could show the day before.
    private func label(for date: Date) -> String {
        if range.usesHourlyBuckets {
            return date.formatted(.dateTime.hour())
        }
        var style = Date.FormatStyle.dateTime.month(.abbreviated).day()
        style.timeZone = .gmt
        return date.formatted(style)
    }
}
