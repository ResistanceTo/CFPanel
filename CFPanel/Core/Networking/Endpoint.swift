import Foundation

/// A Cloudflare API location. Every path segment is percent-encoded exactly once when the URL is
/// built, so callers pass raw names (KV keys, script names, hostnames) and never encode anything.
nonisolated struct Endpoint: Sendable, Equatable {
    private let segments: [String]
    private var queryItems: [URLQueryItem] = []

    init(_ segments: [String]) {
        self.segments = segments
    }

    static func zone(_ zoneID: String, _ segments: String...) -> Endpoint {
        Endpoint(["zones", zoneID] + segments)
    }

    static func account(_ accountID: String, _ segments: String...) -> Endpoint {
        Endpoint(["accounts", accountID] + segments)
    }

    /// Returns a copy with `items` set, replacing existing items that have the same name.
    func setting(query items: [URLQueryItem]) -> Endpoint {
        var copy = self
        for item in items {
            copy.queryItems.removeAll { $0.name == item.name }
            copy.queryItems.append(item)
        }
        return copy
    }

    func url(relativeTo baseURL: URL) throws -> URL {
        guard var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: true) else {
            throw CloudflareAPIError.invalidRequest
        }

        let encodedSegments = try segments.map(Self.encode)
        let basePath = components.percentEncodedPath
        components.percentEncodedPath = (basePath.hasSuffix("/") ? basePath : basePath + "/")
            + encodedSegments.joined(separator: "/")

        if queryItems.isEmpty == false {
            components.queryItems = queryItems
            // URLComponents leaves "+" as is, and servers read it as a space. Pagination cursors can contain it.
            components.percentEncodedQuery = components.percentEncodedQuery?
                .replacingOccurrences(of: "+", with: "%2B")
        }

        guard let url = components.url else {
            throw CloudflareAPIError.invalidRequest
        }
        return url
    }

    /// An empty segment would turn "delete this item" into a request on the whole collection, and dot
    /// segments would walk up the path, so both are rejected.
    private static func encode(_ segment: String) throws -> String {
        guard segment.isEmpty == false, segment != ".", segment != "..",
              let encoded = segment.addingPercentEncoding(withAllowedCharacters: unreservedCharacters)
        else {
            throw CloudflareAPIError.invalidRequest
        }
        return encoded
    }

    private static let unreservedCharacters = CharacterSet(
        charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"
    )
}
