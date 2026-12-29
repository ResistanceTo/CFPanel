import SwiftUI

extension Binding {
    /// Presents while `item` has a value, and clears it on dismissal.
    init<Item: Sendable>(presenting item: Binding<Item?>) where Value == Bool {
        self.init(
            get: { item.wrappedValue != nil },
            set: { isPresented in
                if isPresented == false {
                    item.wrappedValue = nil
                }
            }
        )
    }
}

extension Binding where Value: Sendable {
    /// A control whose change is sent to Cloudflare. It keeps showing the current value until the
    /// change is confirmed.
    static func remote(
        _ value: @autoclosure @escaping @MainActor () -> Value,
        update: @escaping @MainActor (Value) async -> Void
    ) -> Binding<Value> {
        Binding(
            get: { MainActor.assumeIsolated { value() } },
            set: { newValue in
                Task { @MainActor in await update(newValue) }
            }
        )
    }
}
