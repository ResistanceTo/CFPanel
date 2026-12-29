import Foundation
import Synchronization
@testable import CFPanel

nonisolated final class InMemorySecureItem: SecureItem {
    private let data: Mutex<Data?>

    init(_ text: String? = nil) {
        data = Mutex(text.map { Data($0.utf8) })
    }

    var text: String? {
        data.withLock { $0.flatMap { String(data: $0, encoding: .utf8) } }
    }

    func read() throws -> Data? { data.withLock { $0 } }
    func write(_ data: Data) throws { self.data.withLock { $0 = data } }
    func delete() throws { data.withLock { $0 = nil } }
}

/// Lets a test hold a stubbed response back until it has changed something in the meantime.
actor Gate {
    private var isOpen = false
    private var hasArrived = false
    private var waiters: [CheckedContinuation<Void, Never>] = []
    private var arrivalWaiters: [CheckedContinuation<Void, Never>] = []

    /// Called by the stub: reports the arrival and waits until the test opens the gate.
    func pass() async {
        hasArrived = true
        arrivalWaiters.forEach { $0.resume() }
        arrivalWaiters = []
        if isOpen == false {
            await withCheckedContinuation { waiters.append($0) }
        }
    }

    func waitForArrival() async {
        if hasArrived == false {
            await withCheckedContinuation { arrivalWaiters.append($0) }
        }
    }

    func open() {
        isOpen = true
        waiters.forEach { $0.resume() }
        waiters = []
    }
}

/// Collects what features report to the app shell.
final class ShellRecorder {
    private(set) var notices: [String] = []
    private(set) var errors: [any Error] = []
    private(set) var loggedFailures: [any Error] = []

    var actions: AppShellActions {
        AppShellActions(
            presentNotice: { self.notices.append($0) },
            presentError: { self.errors.append($0) },
            logFailure: { self.loggedFailures.append($0) }
        )
    }
}

nonisolated let testAccountID = "0123456789abcdef0123456789abcdef"

extension Workspace {
    /// A workspace that is signed in, with zones `a` and `b` and zone `a` selected.
    static func signedIn(to server: StubServer, shell: ShellRecorder = ShellRecorder()) async throws -> Workspace {
        let api = await server.makeAPI(token: nil)
        let sessionID = await api.startSession(token: "token", isRefreshable: false)
        let workspace = Workspace(api: api, shell: shell.actions)
        workspace.begin(AccountSession(
            id: sessionID,
            accountID: testAccountID,
            method: .accountToken,
            oauthAccountName: nil,
            oauthGrantedScopes: [],
            tokenVerification: TokenVerification(id: "token-id", status: .active)
        ))
        try await workspace.loadZones(preferredZoneID: "a")
        return workspace
    }
}

extension StubResponse {
    nonisolated static let zones = result("""
    [{"id":"a","name":"a.example","status":"active"},{"id":"b","name":"b.example","status":"active"}]
    """)
}

func decode<Value: Decodable>(_ json: String) throws -> Value {
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = CloudflareDate.decodingStrategy
    return try decoder.decode(Value.self, from: Data(json.utf8))
}

nonisolated final class Counter: Sendable {
    private let value = Mutex(0)

    /// Counts up and returns the new value.
    @discardableResult
    func next() -> Int {
        value.withLock {
            $0 += 1
            return $0
        }
    }

    var count: Int { value.withLock { $0 } }
}
