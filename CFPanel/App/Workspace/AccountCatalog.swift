import Foundation
import Observation

/// An account-level list such as Pages projects or R2 buckets, with its loading and failure state.
@Observable
final class AccountCatalog<Item: Identifiable & Sendable>: WorkspaceScoped where Item.ID: Sendable {
    private enum Resource {
        case items
    }

    private(set) var items: [Item] = []
    /// Why the list is empty. Nil until the first load finishes.
    private(set) var statusMessage: String?

    @ObservationIgnored private let workspace: Workspace
    @ObservationIgnored private let emptyMessage: String
    @ObservationIgnored private let fetch: (CloudflareAPI, String) async throws -> [Item]
    private let loader = ResourceLoader<Resource>()

    init(
        workspace: Workspace,
        emptyMessage: String,
        fetch: @escaping (CloudflareAPI, String) async throws -> [Item]
    ) {
        self.workspace = workspace
        self.emptyMessage = emptyMessage
        self.fetch = fetch
        workspace.register(self)
    }

    var isRefreshing: Bool {
        loader.isActive
    }

    func item(id: Item.ID) -> Item? {
        items.first { $0.id == id }
    }

    func refresh(force: Bool = false) async {
        do {
            try await workspace.loadAccountResource(.items, with: loader, force: force, fetch: fetch) { [self] in
                items = $0
                statusMessage = $0.isEmpty ? emptyMessage : nil
            }
        } catch {
            guard error.isCancellation == false else { return }
            items = []
            statusMessage = error.localizedDescription
        }
    }

    func resetAccountState() {
        loader.reset()
        items = []
        statusMessage = nil
    }
}
