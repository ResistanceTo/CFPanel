import Foundation

nonisolated struct AnyCodingKey: CodingKey, Hashable, Sendable, ExpressibleByStringLiteral {
    let stringValue: String
    let intValue: Int?

    init(stringLiteral value: String) {
        stringValue = value
        intValue = nil
    }

    init?(stringValue: String) {
        self.stringValue = stringValue
        intValue = nil
    }

    init?(intValue: Int) {
        stringValue = String(intValue)
        self.intValue = intValue
    }
}

extension KeyedDecodingContainer {
    /// Decodes an enum, or returns nil when Cloudflare sends a case the app does not know yet.
    /// A new value for one field must not make the whole resource unreadable.
    nonisolated func decodeKnown<Value: RawRepresentable>(
        _ type: Value.Type,
        forKey key: Key
    ) throws -> Value? where Value.RawValue == String {
        try decodeIfPresent(String.self, forKey: key).flatMap(Value.init(rawValue:))
    }
}

extension String {
    /// Nil for an empty string, so optional API text can be handled with one `if let`.
    nonisolated var nonEmpty: String? {
        isEmpty ? nil : self
    }

    nonisolated var trimmed: String {
        trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Non-empty lines without surrounding whitespace.
    nonisolated var trimmedLines: [String] {
        split(whereSeparator: \.isNewline).map { String($0).trimmed }.filter { $0.isEmpty == false }
    }

    /// Turns an API identifier such as `pending_validation` into `Pending Validation`.
    nonisolated var humanized: String {
        replacingOccurrences(of: "_", with: " ").localizedCapitalized
    }

    nonisolated var middleEllipsizedToken: String {
        count > 14 ? "\(prefix(6))...\(suffix(4))" : self
    }
}

extension Date {
    nonisolated var shortDateTime: String {
        formatted(date: .abbreviated, time: .shortened)
    }
}

extension Int64 {
    nonisolated var bytesFormatted: String {
        ByteCountFormatter.string(fromByteCount: self, countStyle: .binary)
    }

    /// Full digits below 100,000, then `123k`, `4.56m`, and so on.
    nonisolated var compactAbbreviated: String {
        let magnitude = abs(Double(self))
        let units: [(threshold: Double, suffix: String)] = [
            (1_000_000_000_000, "t"),
            (1_000_000_000, "b"),
            (1_000_000, "m"),
            (1_000, "k")
        ]

        guard magnitude >= 100_000, let unit = units.first(where: { magnitude >= $0.threshold }) else {
            return formatted(.number.grouping(.automatic))
        }

        let scaled = Double(self) / unit.threshold
        let fractionDigits = switch abs(scaled) {
        case 100...: 0
        case 10...: 1
        default: 2
        }
        return scaled.formatted(.number.precision(.fractionLength(0 ... fractionDigits)).grouping(.never)) + unit.suffix
    }
}

extension Int {
    nonisolated var compactAbbreviated: String {
        Int64(self).compactAbbreviated
    }
}

extension Sequence {
    /// Sorts by date, newest first. Items without a date come last, in their original order.
    nonisolated func sorted(byNewest date: (Element) -> Date?) -> [Element] {
        sorted { (date($0) ?? .distantPast) > (date($1) ?? .distantPast) }
    }
}

extension Result where Failure == any Error {
    /// Captures a failure as a value, for screens that show the parts that did load.
    init(catching operation: () async throws -> Success) async {
        do {
            self = .success(try await operation())
        } catch {
            self = .failure(error)
        }
    }

    nonisolated var value: Success? {
        try? get()
    }

    nonisolated var errorMessage: String? {
        guard case .failure(let error) = self else { return nil }
        return error.localizedDescription
    }
}
