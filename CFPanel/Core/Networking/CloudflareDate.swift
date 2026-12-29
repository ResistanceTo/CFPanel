import Foundation

/// Cloudflare mixes timestamps with and without fractional seconds, with up to nine digits, sometimes
/// for the same field. `JSONDecoder`'s built-in ISO 8601 strategy rejects fractions on older systems.
nonisolated enum CloudflareDate {
    static func parse(_ value: String) -> Date? {
        guard let dot = value.firstIndex(of: ".") else {
            return dateTimeFormatter.date(from: value) ?? dayFormatter.date(from: value)
        }

        let fractionStart = value.index(after: dot)
        let fractionEnd = value[fractionStart...].firstIndex { $0.isNumber == false } ?? value.endIndex
        guard let wholeSeconds = dateTimeFormatter.date(from: String(value[..<dot] + value[fractionEnd...])),
              let fraction = Double("0.\(value[fractionStart ..< fractionEnd])")
        else {
            return nil
        }
        return wholeSeconds.addingTimeInterval(fraction)
    }

    static func dateTimeString(from date: Date) -> String {
        dateTimeFormatter.string(from: date)
    }

    static func dayString(from date: Date) -> String {
        dayFormatter.string(from: date)
    }

    static let decodingStrategy: JSONDecoder.DateDecodingStrategy = .custom { decoder in
        let container = try decoder.singleValueContainer()
        let value = try container.decode(String.self)
        guard let date = parse(value) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Unrecognized date format.")
        }
        return date
    }

    // Both formatters are documented as thread-safe once configured.
    nonisolated(unsafe) private static let dateTimeFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    private static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()
}
