import Foundation

/// Turns a request URL into something safe to log: resource names, IDs, and query values are removed.
nonisolated enum RequestRedactor {
    static func describe(_ url: URL?) -> String {
        guard let url else { return "unknown-url" }

        let segments = url.path(percentEncoded: true)
            .split(separator: "/")
            .map { $0.removingPercentEncoding ?? String($0) }
        let path = segments.enumerated().map { index, segment in
            redact(segment, after: index > 0 ? segments[index - 1] : nil)
        }

        let queryNames = URLComponents(url: url, resolvingAgainstBaseURL: true)?
            .queryItems?
            .map { $0.value == nil ? $0.name : "\($0.name)=<redacted>" } ?? []

        return "/" + path.joined(separator: "/")
            + (queryNames.isEmpty ? "" : "?" + queryNames.joined(separator: "&"))
    }

    private static func redact(_ segment: String, after previous: String?) -> String {
        guard let previous else { return segment }
        if actionSegments[previous]?.contains(segment) == true {
            return segment
        }
        if let placeholder = placeholders[previous] {
            return placeholder
        }
        return isLikelyIdentifier(segment) ? "{id}" : segment
    }

    private static func isLikelyIdentifier(_ value: String) -> Bool {
        value.count >= 20 && value.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }
            && value.contains(where: \.isNumber)
    }

    private static let actionSegments: [String: Set<String>] = [
        "dns_records": ["export", "import", "scan"],
        "tokens": ["verify"],
        "rules": ["catch_all"],
        "rulesets": ["phases"]
    ]

    private static let placeholders: [String: String] = [
        "accounts": "{account}",
        "zones": "{zone}",
        "dns_records": "{record}",
        "namespaces": "{namespace}",
        "values": "{key}",
        "metadata": "{key}",
        "scripts": "{script}",
        "versions": "{version}",
        "projects": "{project}",
        "deployments": "{deployment}",
        "routes": "{route}",
        "domains": "{domain}",
        "subdomains": "{subdomain}",
        "buckets": "{bucket}",
        "queues": "{queue}",
        "database": "{database}",
        "indexes": "{index}",
        "configs": "{config}",
        "rulesets": "{ruleset}",
        "rules": "{rule}",
        "tokens": "{token}"
    ]
}
