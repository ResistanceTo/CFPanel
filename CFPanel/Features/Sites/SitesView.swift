import SwiftUI

struct SitesView: View {
    @Environment(Workspace.self) private var workspace
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @AppStorage("pinned_zone_id") private var pinnedZoneID = ""
    @State private var path: [SitesRoute] = []
    @State private var selectedRoute: SitesRoute? = .overview

    var body: some View {
        if horizontalSizeClass == .regular {
            regularLayout
        } else {
            compactLayout
        }
    }

    private var compactLayout: some View {
        NavigationStack(path: $path) {
            List {
                currentZoneSection
                routeSection("Status & Inventory", routes: [.overview, .dnsRecords])
                routeSection("Routing & Delivery", routes: [.dnsSettings, .sslTLS, .caching])
                routeSection("Mail Flows", routes: [.emailRouting, .emailSending])
                routeSection("Site Controls", routes: [.advancedSettings])
                zonesSection
            }
            .navigationTitle("Sites")
            .refreshable { await workspace.refresh(preferredZoneID: pinnedZoneID) }
            .navigationDestination(for: SitesRoute.self, destination: destination)
        }
    }

    private var regularLayout: some View {
        NavigationSplitView {
            List(selection: $selectedRoute) {
                currentZoneSection
                routeSection("Workspace", routes: SitesRoute.allCases)
                zonesSection
            }
            .navigationTitle("Sites")
            .navigationSplitViewColumnWidth(min: 320, ideal: 360)
            .refreshable { await workspace.refresh(preferredZoneID: pinnedZoneID) }
        } detail: {
            NavigationStack {
                if let selectedRoute {
                    destination(for: selectedRoute)
                } else {
                    ContentUnavailableView(
                        "Select a Site Tool",
                        systemImage: "square.grid.2x2",
                        description: Text("Choose a workspace tool from the sidebar to manage the active site.")
                    )
                }
            }
        }
    }

    private func routeSection(_ title: LocalizedStringResource, routes: [SitesRoute]) -> some View {
        Section {
            ForEach(routes) { route in
                NavigationLink(value: route) {
                    CompactNavigationRow(
                        title: route.title,
                        subtitle: route.subtitle,
                        systemImage: route.systemImage
                    )
                }
            }
        } header: {
            Text(title)
        }
    }

    @ViewBuilder
    private func destination(for route: SitesRoute) -> some View {
        switch route {
        case .overview: SiteOverviewView()
        case .dnsRecords: DNSRecordsView()
        case .dnsSettings: SiteDNSSettingsView()
        case .sslTLS: SiteSSLTLSView()
        case .caching: SiteCachingView()
        case .emailRouting: EmailRoutingView()
        case .emailSending: EmailSendingView()
        case .advancedSettings: ZoneSettingsDirectoryView()
        }
    }

    private var currentZoneSection: some View {
        Section {
            Picker("Switch Site", selection: selectedZoneID) {
                ForEach(workspace.zones) { zone in
                    Text(zone.name).tag(zone.id as String?)
                }
            }
            .disabled(workspace.zones.isEmpty)

            if let zone = workspace.selectedZone {
                LabeledContent("Site Status", value: String(localized: zone.statusTitle))
            } else {
                Text("Select a site below before opening zone-scoped tools.")
                    .foregroundStyle(.secondary)
            }

            if let lastRefreshAt = workspace.lastRefreshAt {
                LabeledContent("Sites Refreshed", value: lastRefreshAt.shortDateTime)
            }
        } header: {
            Text("Current Site")
        } footer: {
            Text("Sites owns active site selection. Token status and storage are managed in Settings.")
        }
    }

    private var zonesSection: some View {
        Section("All Sites") {
            Text("Tap to switch the active site. Default site is managed in Settings.")
                .footnoteStyle()

            if workspace.zones.isEmpty {
                ContentUnavailableView("No Zone Found", systemImage: "globe")
                    .frame(maxWidth: .infinity)
            } else {
                ForEach(workspace.zones) { zone in
                    Button {
                        workspace.selectZone(zone.id)
                    } label: {
                        ZoneRow(
                            zone: zone,
                            isCurrent: zone.id == workspace.selectedZoneID,
                            isDefault: zone.id == pinnedZoneID
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var selectedZoneID: Binding<String?> {
        Binding(
            get: { workspace.selectedZoneID },
            set: { workspace.selectZone($0) }
        )
    }
}

private struct ZoneRow: View {
    let zone: CloudflareZone
    let isCurrent: Bool
    let isDefault: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: isCurrent ? "checkmark.circle.fill" : "globe")
                .foregroundStyle(isCurrent ? .blue : .secondary)
                .frame(width: 22)

            VStack(alignment: .leading, spacing: 4) {
                Text(zone.name)
                    .font(.subheadline.weight(.semibold))
                Text(zone.statusTitle)
                    .footnoteStyle()
            }

            Spacer(minLength: 0)

            VStack(alignment: .trailing, spacing: 6) {
                if isCurrent {
                    badge("Current", systemImage: "checkmark.circle.fill", tint: .blue)
                }
                if isDefault {
                    badge("Default", systemImage: "pin.fill", tint: .secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
    }

    private func badge(_ title: LocalizedStringResource, systemImage: String, tint: Color) -> some View {
        Label(title, systemImage: systemImage)
            .font(.caption.weight(.semibold))
            .foregroundStyle(tint)
    }
}

private enum SitesRoute: Hashable, CaseIterable, Identifiable {
    case overview
    case dnsRecords
    case dnsSettings
    case sslTLS
    case caching
    case emailRouting
    case emailSending
    case advancedSettings

    var id: Self { self }

    var title: LocalizedStringResource {
        switch self {
        case .overview: "Overview"
        case .dnsRecords: "DNS Records"
        case .dnsSettings: "DNS Settings"
        case .sslTLS: "SSL/TLS"
        case .caching: "Caching"
        case .emailRouting: "Email Routing"
        case .emailSending: "Email Sending"
        case .advancedSettings: "Advanced Settings"
        }
    }

    var subtitle: LocalizedStringResource {
        switch self {
        case .overview:
            "Status, account, registrar, and nameserver metadata for the active site."
        case .dnsRecords:
            "Records, imports, and scan review for the active site."
        case .dnsSettings:
            "Zone mode, CNAME flattening, and nameserver TTL."
        case .sslTLS:
            "Encryption mode, minimum TLS version, and HTTPS-related controls."
        case .caching:
            "Development Mode and Always Online are grouped here as delivery controls."
        case .emailRouting:
            "Enable receiving, review DNS readiness, manage destination addresses, and inspect routing rules."
        case .emailSending:
            "Inspect sending subdomains and the DNS records required for outbound mail."
        case .advancedSettings:
            "Zone controls and edge features that are not already exposed in the primary site menus."
        }
    }

    var systemImage: String {
        switch self {
        case .overview: "info.circle"
        case .dnsRecords: "network"
        case .dnsSettings: "server.rack"
        case .sslTLS: "lock.shield"
        case .caching: "externaldrive.badge.checkmark"
        case .emailRouting: "envelope.badge"
        case .emailSending: "paperplane"
        case .advancedSettings: "slider.horizontal.3"
        }
    }
}
