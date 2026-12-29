import SwiftUI
import Testing
import UIKit
@testable import CFPanel

/// Renders the screens with realistic data. Catches what the compiler cannot: a missing environment
/// object, a layout that crashes, or a screen that never requests its data.
@Suite(.serialized)
struct ScreenTests {
    @Test(arguments: Screen.allCases)
    func renders(screen: Screen) async throws {
        try await render(screen, name: screen.rawValue, respond: CloudflareFixture.respond)
    }

    /// A token without the permissions for a screen must not end the session or raise alerts.
    @Test(arguments: Screen.allCases.filter { $0.expectedRequests.isEmpty == false })
    func rendersWithoutPermission(screen: Screen) async throws {
        try await render(screen, name: "\(screen.rawValue)-denied") { request in
            if request.path == "/zones" || request.path.hasSuffix("/tokens/verify") {
                return CloudflareFixture.respond(to: request)
            }
            return .failure(403, message: "Authentication error")
        }
    }

    private func render(_ screen: Screen, name: String, respond: @escaping StubServer.Handler) async throws {
        let server = StubServer(respond)
        let container = AppContainer(
            urlSession: server.session,
            credentialStore: CredentialStore(
                item: InMemorySecureItem(screen.isSignedIn ? #"{"token":"t","accountID":"\#(testAccountID)"}"# : nil),
                legacyItem: InMemorySecureItem(),
                legacyAccountID: { "" }
            ),
            oauthTokenItem: InMemorySecureItem()
        )
        await container.authentication.restoreSession(preferredZoneID: "a")
        #expect(container.authentication.isSignedIn == screen.isSignedIn)

        let window = try show(screen.view(container).environment(container))
        defer { window.isHidden = true }

        for path in screen.expectedRequests {
            try await wait { server.requests(to: path).isEmpty == false }
        }
        // Lets SwiftUI draw the result of the last response.
        try await Task.sleep(for: .milliseconds(300))
        try save(window, name: name)
        #expect(container.appModel.alert == nil)
        #expect(container.authentication.isSignedIn == screen.isSignedIn)
    }

    private func show(_ view: some View) throws -> UIWindow {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: view)
        if ProcessInfo.processInfo.environment["SCREENSHOT_STYLE"] == "dark" {
            window.overrideUserInterfaceStyle = .dark
        }
        window.makeKeyAndVisible()
        window.layoutIfNeeded()
        return window
    }

    private func wait(until condition: () -> Bool) async throws {
        for _ in 0 ..< 200 where condition() == false {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(condition(), "The screen did not request its data.")
    }

    /// Set `TEST_RUNNER_SCREENSHOT_DIR` to look at the screens.
    private func save(_ window: UIWindow, name: String) throws {
        guard let directory = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"] else { return }
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        try image.pngData()?.write(to: URL(filePath: directory).appending(path: "\(name).png"))
    }
}

nonisolated enum Screen: String, CaseIterable, Sendable {
    case signIn, signInWithOAuth, signInWithToken, monitor, analytics, performance, auditLog, sites, siteOverview, dns, dnsEditor, dnsSettings, tls, caching
    case advancedSettings, emailRouting, emailSending, incidentResponse, rules, rulesPhase, platform, pages
    case pagesDeployments, pagesLogs, pagesDomains, workers, workerExposure, workerReleases, workerConfiguration
    case dataServices, kvNamespace, kvEditor, queue, hyperdrive, settings

    var isSignedIn: Bool { [.signIn, .signInWithOAuth, .signInWithToken].contains(self) == false }

    var expectedRequests: [String] {
        let account = "/accounts/\(testAccountID)"
        return switch self {
        case .signIn, .signInWithOAuth, .signInWithToken, .platform, .dataServices, .settings, .sites, .dnsEditor, .kvEditor, .advancedSettings, .rules: []
        case .monitor, .analytics, .performance: ["/graphql"]
        case .auditLog: ["\(account)/logs/audit"]
        case .siteOverview: ["/zones/a"]
        case .dns: ["/zones/a/dns_records"]
        case .dnsSettings: ["/zones/a/dns_settings"]
        case .tls: ["/zones/a/settings/ssl", "/zones/a/settings/always_use_https"]
        case .caching: ["/zones/a/settings/cache_level", "/zones/a/settings/development_mode"]
        case .emailRouting: ["/zones/a/email/routing", "\(account)/email/routing/addresses"]
        case .emailSending: ["/zones/a/email/sending/subdomains"]
        case .incidentResponse: ["/zones/a/settings/security_level"]
        case .rulesPhase: ["/zones/a/rulesets/phases/http_request_firewall_custom/entrypoint"]
        case .pages: ["\(account)/pages/projects"]
        case .pagesDeployments: ["\(account)/pages/projects/shop/deployments"]
        case .pagesLogs: ["\(account)/pages/projects/shop/deployments/d1/history/logs"]
        case .pagesDomains: ["\(account)/pages/projects/shop/domains"]
        case .workers: ["\(account)/workers/scripts", "/zones/a/workers/routes", "/graphql"]
        case .workerExposure: ["\(account)/workers/scripts/api/subdomain", "\(account)/workers/domains"]
        case .workerReleases: ["\(account)/workers/scripts/api/deployments", "\(account)/workers/scripts/api/versions"]
        case .workerConfiguration: ["\(account)/workers/scripts/api/settings"]
        case .kvNamespace: ["\(account)/storage/kv/namespaces/n/keys"]
        case .queue: ["\(account)/queues/q"]
        case .hyperdrive: ["\(account)/hyperdrive/configs/h"]
        }
    }

    @MainActor
    @ViewBuilder
    func view(_ container: AppContainer) -> some View {
        switch self {
        case .signIn: AuthenticationView()
        case .monitor: DashboardView()
        case .sites: SitesView()
        case .platform: AccountView()
        case .settings: SettingsView()
        default: NavigationStack { detail(container) }
        }
    }

    @MainActor
    @ViewBuilder
    private func detail(_ container: AppContainer) -> some View {
        switch self {
        case .signInWithOAuth: OAuthPermissionsView()
        case .signInWithToken: AccountTokenSignInView()
        case .analytics: TrafficAnalyticsView()
        case .performance: TrafficPerformanceView()
        case .auditLog: AuditLogView()
        case .siteOverview: SiteOverviewView()
        case .dns: DNSRecordsView()
        case .dnsEditor: DNSRecordEditorView(draft: DNSRecordDraft(record: CloudflareFixture.srvRecord))
        case .dnsSettings: SiteDNSSettingsView()
        case .tls: SiteSSLTLSView()
        case .caching: SiteCachingView()
        case .advancedSettings: ZoneSettingsDirectoryView()
        case .emailRouting: EmailRoutingView()
        case .emailSending: EmailSendingView()
        case .incidentResponse: IncidentResponseView()
        case .rules: RulesCenterView()
        case .rulesPhase: RulesPhaseView(phase: .firewallCustom)
        case .pages: PagesCatalogView()
        case .pagesDeployments: PagesDeploymentsView(project: CloudflareFixture.project)
        case .pagesLogs: PagesDeploymentLogsView(projectName: "shop", deployment: CloudflareFixture.deployment)
        case .pagesDomains: PagesDomainsView(project: CloudflareFixture.project)
        case .workers: WorkersCatalogView()
        case .workerExposure: WorkerExposureView(scriptName: "api")
        case .workerReleases: WorkerReleasesView(scriptName: "api")
        case .workerConfiguration: WorkerConfigurationView(scriptName: "api")
        case .dataServices: DataServicesView()
        case .kvNamespace: KVNamespaceView(namespace: CloudflareFixture.namespace)
        case .kvEditor: KVKeyEditorView(namespace: CloudflareFixture.namespace, draft: KVKeyDraft()) {}
        case .queue: QueueView(queue: CloudflareFixture.queue)
        case .hyperdrive: HyperdriveConfigView(config: CloudflareFixture.hyperdrive)
        default: EmptyView()
        }
    }
}
