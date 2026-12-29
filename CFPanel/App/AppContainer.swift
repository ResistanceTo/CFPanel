import SwiftUI

/// The composition root: creates the services and feature view models and connects them.
final class AppContainer {
    let appModel = AppModel()
    let workspace: Workspace
    let authentication: AuthenticationViewModel
    let dashboard: DashboardViewModel
    let dns: DNSViewModel
    let zoneSettings: ZoneSettingsViewModel
    let security: SecurityViewModel
    let rules: RulesViewModel
    let mail: MailViewModel
    let pages: PagesViewModel
    let workers: WorkersViewModel
    let dataServices: DataServicesViewModel

    init(
        urlSession: URLSession = .cloudflare,
        credentialStore: CredentialStore = CredentialStore(),
        oauthTokenItem: any SecureItem = KeychainItem(service: "org.zhaohe.CFPanel.cloudflare-oauth")
    ) {
        let oauthClient = OAuthClient(urlSession: urlSession)
        let tokenManager = OAuthTokenManager(item: oauthTokenItem, client: oauthClient)
        let api = CloudflareAPI(urlSession: urlSession) {
            try await tokenManager.validTokens()?.accessToken
        }
        let shell = AppShellActions.live(appModel)

        workspace = Workspace(api: api, shell: shell)
        authentication = AuthenticationViewModel(
            workspace: workspace,
            shell: shell,
            credentialStore: credentialStore,
            tokenManager: tokenManager,
            oauthClient: oauthClient
        )
        dashboard = DashboardViewModel(workspace: workspace)
        dns = DNSViewModel(workspace: workspace)
        zoneSettings = ZoneSettingsViewModel(workspace: workspace)
        security = SecurityViewModel(workspace: workspace)
        rules = RulesViewModel(workspace: workspace)
        mail = MailViewModel(workspace: workspace)
        pages = PagesViewModel(workspace: workspace)
        workers = WorkersViewModel(workspace: workspace)
        dataServices = DataServicesViewModel(workspace: workspace)
    }
}

extension View {
    func environment(_ container: AppContainer) -> some View {
        environment(container.appModel)
            .environment(container.workspace)
            .environment(container.authentication)
            .environment(container.dashboard)
            .environment(container.dns)
            .environment(container.zoneSettings)
            .environment(container.security)
            .environment(container.rules)
            .environment(container.mail)
            .environment(container.pages)
            .environment(container.workers)
            .environment(container.dataServices)
    }
}
