import Foundation

/// Decides whether a failed request may be sent again. Only requests that cannot change Cloudflare
/// state are retried, so a slow response never turns into a duplicated purge, rule, or record.
nonisolated struct RetryPolicy: Sendable {
    var maxAttempts = 3
    /// Wait before the second attempt. The third waits three times as long.
    var baseDelay: Duration = .milliseconds(300)
    var maxDelay: Duration = .seconds(60)

    func delay(afterStatus statusCode: Int, retryAfter: String?, attempt: Int, isReadOnly: Bool) -> Duration? {
        guard isReadOnly, attempt < maxAttempts, statusCode == 429 || (500 ... 599).contains(statusCode) else {
            return nil
        }
        if statusCode == 429, let seconds = retryAfter.flatMap({ Self.seconds(fromRetryAfter: $0) }) {
            return min(.seconds(seconds), maxDelay)
        }
        return backoff(attempt: attempt)
    }

    func delay(after error: any Error, attempt: Int, isReadOnly: Bool) -> Duration? {
        guard isReadOnly, attempt < maxAttempts,
              let urlError = error as? URLError,
              Self.transientErrorCodes.contains(urlError.code)
        else {
            return nil
        }
        return backoff(attempt: attempt)
    }

    /// `Retry-After` is either a number of seconds or an HTTP date.
    static func seconds(fromRetryAfter value: String, now: Date = Date()) -> Double? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if let seconds = Double(trimmed), seconds.isFinite {
            return max(seconds, 0)
        }
        return httpDateFormatter.date(from: trimmed).map { max($0.timeIntervalSince(now), 0) }
    }

    private func backoff(attempt: Int) -> Duration {
        attempt == 1 ? baseDelay : baseDelay * 3
    }

    private static let transientErrorCodes: Set<URLError.Code> = [
        .timedOut,
        .cannotFindHost,
        .cannotConnectToHost,
        .networkConnectionLost,
        .dnsLookupFailed,
        .notConnectedToInternet,
        .secureConnectionFailed,
        .internationalRoamingOff,
        .callIsActive,
        .dataNotAllowed
    ]

    private static let httpDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "EEE',' dd MMM yyyy HH':'mm':'ss z"
        return formatter
    }()
}
