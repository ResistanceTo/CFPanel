import Foundation

/// The narrow bridge from features to the app shell, so features never hold `AppModel`.
struct AppShellActions {
    var presentNotice: (String) -> Void = { _ in }
    var presentError: (any Error) -> Void = { _ in }
    var logFailure: (any Error) -> Void = { _ in }

    static func live(_ appModel: AppModel) -> AppShellActions {
        AppShellActions(
            presentNotice: { [weak appModel] in appModel?.presentNotice($0) },
            presentError: { [weak appModel] in appModel?.presentError($0) },
            logFailure: { [weak appModel] in appModel?.logFailure($0) }
        )
    }
}
