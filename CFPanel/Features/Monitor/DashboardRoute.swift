import Foundation

enum DashboardRoute: Hashable, CaseIterable, Identifiable {
    case overview
    case analytics
    case performance
    case activity
    case incidentResponse

    var id: Self { self }

    var title: LocalizedStringResource {
        switch self {
        case .overview: "Overview"
        case .analytics: "Traffic Analytics"
        case .performance: "Performance"
        case .activity: "Audit Log"
        case .incidentResponse: "Incident Response"
        }
    }

    var subtitle: LocalizedStringResource {
        switch self {
        case .overview:
            "Start from the current site snapshot, then branch into analytics, performance, or incident handling."
        case .analytics:
            "Open 24H, 7D, or 30D trend charts and request health for the active site."
        case .performance:
            "Review cache efficiency, audience shape, and content distribution for the active site."
        case .activity:
            "Review account-level actions with filters for site scope, actor, and time range."
        case .incidentResponse:
            "Toggle Under Attack Mode or purge cache for the active site."
        }
    }

    var systemImage: String {
        switch self {
        case .overview: "square.grid.2x2"
        case .analytics: "chart.xyaxis.line"
        case .performance: "speedometer"
        case .activity: "list.bullet.rectangle"
        case .incidentResponse: "bolt.shield"
        }
    }
}
