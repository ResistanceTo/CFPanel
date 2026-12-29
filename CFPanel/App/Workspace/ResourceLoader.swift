import Foundation
import Observation

/// Tracks what a feature has loaded for the current zone or account, and whether it is busy.
///
/// Views may ask for the same resource at the same time, for example a screen and the detail pushed on
/// top of it. Those calls share one request, and it finishes even when the view that started it goes away.
@Observable
final class ResourceLoader<Key: Hashable> {
    private(set) var isActive = false
    /// Why the latest load of a resource failed, for the screen that shows it. Without this, a failed load
    /// would look like an empty result.
    private(set) var failures: [Key: String] = [:]

    @ObservationIgnored private var activeCount = 0
    @ObservationIgnored private var loadedKeys: Set<Key> = []
    @ObservationIgnored private var tasks: [Key: Task<Void, any Error>] = [:]

    /// Runs `operation` unless the resource is already loaded. A forced load replaces one in flight,
    /// because that one may have started before the change that made a reload necessary.
    func load(_ key: Key, force: Bool = false, operation: @escaping () async throws -> Void) async throws {
        if force {
            tasks[key]?.cancel()
        } else if loadedKeys.contains(key) {
            return
        } else if let task = tasks[key] {
            return try await task.value
        }

        let task = Task { try await operation() }
        tasks[key] = task
        defer {
            if tasks[key] == task {
                tasks[key] = nil
            }
        }

        do {
            try await track { try await task.value }
        } catch {
            if tasks[key] == task, error.isCancellation == false {
                failures[key] = error.localizedDescription
            }
            throw error
        }
        if tasks[key] == task {
            loadedKeys.insert(key)
            failures[key] = nil
        }
    }

    /// Marks the feature as busy while `operation` runs.
    func track<Value>(_ operation: () async throws -> Value) async rethrows -> Value {
        activeCount += 1
        updateActivity()
        defer {
            activeCount -= 1
            updateActivity()
        }
        return try await operation()
    }

    /// Cancels loads in flight and forgets what was loaded.
    func reset() {
        tasks.values.forEach { $0.cancel() }
        tasks.removeAll()
        loadedKeys.removeAll()
        failures.removeAll()
    }

    /// Like `reset`, for a single resource.
    func forget(_ key: Key) {
        tasks.removeValue(forKey: key)?.cancel()
        loadedKeys.remove(key)
        failures[key] = nil
    }

    private func updateActivity() {
        let isActive = activeCount > 0
        if self.isActive != isActive {
            self.isActive = isActive
        }
    }
}
