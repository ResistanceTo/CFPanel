import Foundation

enum AppTab: Hashable, CaseIterable, Identifiable {
    case dashboard
    case sites
    case security
    case account
    case settings

    var id: Self { self }

    var title: LocalizedStringResource {
        switch self {
        case .dashboard: "Monitor"
        case .sites: "Sites"
        case .security: "Security"
        case .account: "Platform"
        case .settings: "Settings"
        }
    }

    var systemImage: String {
        switch self {
        case .dashboard: "waveform.path.ecg"
        case .sites: "globe"
        case .security: "shield.lefthalf.filled"
        case .account: "shippingbox"
        case .settings: "gearshape"
        }
    }
}
