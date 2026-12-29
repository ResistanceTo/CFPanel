import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var appModel
    @Environment(AuthenticationViewModel.self) private var authentication
    @AppStorage("pinned_zone_id") private var pinnedZoneID = ""

    var body: some View {
        Group {
            if authentication.isRestoring {
                restoringView
            } else if authentication.isSignedIn {
                mainTabs
            } else {
                AuthenticationView()
            }
        }
        .task {
            await authentication.restoreSession(preferredZoneID: pinnedZoneID)
        }
        .presentsAppAlerts()
    }

    private var restoringView: some View {
        VStack(spacing: 16) {
            ProgressView()
                .controlSize(.large)
            Text("Connecting to Cloudflare")
                .font(.headline)
            Text("Checking for a saved token and restoring your Cloudflare session.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemGroupedBackground))
    }

    private var mainTabs: some View {
        @Bindable var appModel = appModel

        return TabView(selection: $appModel.selectedTab) {
            ForEach(AppTab.allCases) { tab in
                content(for: tab)
                    .tabItem { Label(tab.title, systemImage: tab.systemImage) }
                    .tag(tab)
            }
        }
    }

    @ViewBuilder
    private func content(for tab: AppTab) -> some View {
        switch tab {
        case .dashboard: DashboardView()
        case .sites: SitesView()
        case .security: SecurityView()
        case .account: AccountView()
        case .settings: SettingsView()
        }
    }
}

private struct AppAlertModifier: ViewModifier {
    @Environment(AppModel.self) private var appModel

    func body(content: Content) -> some View {
        @Bindable var appModel = appModel

        content.alert(
            Text(appModel.alert?.title ?? ""),
            isPresented: Binding(presenting: $appModel.alert),
            presenting: appModel.alert
        ) { _ in
        } message: { alert in
            Text(alert.message)
        }
    }
}

extension View {
    /// Shows the alerts that features send to the app shell.
    func presentsAppAlerts() -> some View {
        modifier(AppAlertModifier())
    }
}

#Preview {
    RootView()
        .environment(AppContainer())
}
