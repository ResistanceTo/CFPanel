import Foundation
import Observation

/// State of a screen that loads one value for itself and does not share it.
@Observable
final class ScreenLoader<Value> {
    var value: Value?
    private(set) var errorMessage: String?
    private(set) var isLoading = false

    @ObservationIgnored private var generation = 0

    /// Whether to show progress in place of content.
    var isLoadingInitially: Bool {
        isLoading && value == nil
    }

    /// Drops the value and ignores a load in flight, because both belong to something no longer on screen.
    func reset() {
        generation += 1
        value = nil
        errorMessage = nil
        isLoading = false
    }

    /// Runs `operation` and keeps its result. When loads overlap, only the latest one counts.
    func load(_ operation: () async throws -> Value) async {
        generation += 1
        let current = generation
        isLoading = true

        do {
            let value = try await operation()
            guard current == generation else { return }
            self.value = value
            errorMessage = nil
        } catch {
            guard current == generation else { return }
            if error.isCancellation == false {
                errorMessage = error.localizedDescription
            }
        }
        isLoading = false
    }
}

/// State of the changes a screen can make, one at a time, with the outcome shown on the screen.
@Observable
final class ScreenAction {
    private(set) var isRunning = false
    var message: String?

    /// Runs `action` and shows the message it returns, or its failure.
    func run(_ action: () async throws -> String?) async {
        isRunning = true
        defer { isRunning = false }

        do {
            message = try await action()
        } catch {
            message = error.isCancellation ? nil : error.localizedDescription
        }
    }
}
