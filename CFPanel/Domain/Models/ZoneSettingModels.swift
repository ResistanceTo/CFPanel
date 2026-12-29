import Foundation

/// A value stored under `/zones/{id}/settings/{setting}`.
nonisolated protocol ZoneSettingValue: Sendable {
    init?(settingValue: JSONValue)
    var settingValue: JSONValue { get }
}

extension ZoneSettingValue where Self: RawRepresentable, RawValue == String {
    nonisolated init?(settingValue: JSONValue) {
        guard let rawValue = settingValue.stringValue else { return nil }
        self.init(rawValue: rawValue)
    }

    nonisolated var settingValue: JSONValue { .string(rawValue) }
}

extension Bool: ZoneSettingValue {
    nonisolated init?(settingValue: JSONValue) {
        switch settingValue {
        case .bool(let value): self = value
        // `tls_1_3` is `zrt` while 0-RTT is on as well.
        case .string("on"), .string("zrt"): self = true
        case .string("off"): self = false
        default: return nil
        }
    }

    nonisolated var settingValue: JSONValue { .string(self ? "on" : "off") }
}

extension Int: ZoneSettingValue {
    nonisolated init?(settingValue: JSONValue) {
        guard let value = settingValue.intValue else { return nil }
        self = value
    }

    nonisolated var settingValue: JSONValue { .number(Double(self)) }
}

/// Ties a setting ID to the type of its value.
nonisolated struct ZoneSetting<Value: ZoneSettingValue>: Sendable {
    let id: String
}

extension ZoneSetting where Value == SecurityLevel {
    nonisolated static var securityLevel: Self { Self(id: "security_level") }
}

extension ZoneSetting where Value == CloudflareSSLMode {
    nonisolated static var sslMode: Self { Self(id: "ssl") }
}

extension ZoneSetting where Value == MinimumTLSVersion {
    nonisolated static var minimumTLSVersion: Self { Self(id: "min_tls_version") }
}

extension ZoneSetting where Value == HSTSSettings {
    nonisolated static var hsts: Self { Self(id: "security_header") }
}

extension ZoneSetting where Value == CacheLevel {
    nonisolated static var cacheLevel: Self { Self(id: "cache_level") }
}

extension ZoneSetting where Value == Int {
    nonisolated static var browserCacheTTL: Self { Self(id: "browser_cache_ttl") }
}

extension ZoneSetting where Value == Bool {
    nonisolated static func toggle(_ toggle: ZoneToggle) -> Self { Self(id: toggle.rawValue) }
}

/// An on/off zone setting. The raw value is Cloudflare's setting ID.
nonisolated enum ZoneToggle: String, CaseIterable, Identifiable, Sendable {
    case alwaysUseHTTPS = "always_use_https"
    case automaticHTTPSRewrites = "automatic_https_rewrites"
    case developmentMode = "development_mode"
    case alwaysOnline = "always_online"
    case browserIntegrityCheck = "browser_check"
    case waf
    case botFightMode = "bot_fight_mode"
    case http3
    case tls13 = "tls_1_3"
    case webSockets = "websockets"
    case zeroRTT = "0rtt"
    case ipGeolocation = "ip_geolocation"
    case webP = "webp"

    static let https: [ZoneToggle] = [.alwaysUseHTTPS, .automaticHTTPSRewrites]
    static let caching: [ZoneToggle] = [.developmentMode, .alwaysOnline]
    static let traffic: [ZoneToggle] = https + caching
    static let security: [ZoneToggle] = [.browserIntegrityCheck, .waf, .botFightMode]
    static let edge: [ZoneToggle] = [.http3, .tls13, .webSockets, .zeroRTT, .ipGeolocation, .webP]

    var id: String { rawValue }

    var title: String {
        switch self {
        case .alwaysUseHTTPS: "Always Use HTTPS"
        case .automaticHTTPSRewrites: "Automatic HTTPS Rewrites"
        case .developmentMode: "Development Mode"
        case .alwaysOnline: "Always Online"
        case .browserIntegrityCheck: "Browser Integrity Check"
        case .waf: "Cloudflare WAF"
        case .botFightMode: "Bot Fight Mode"
        case .http3: "HTTP/3"
        case .tls13: "TLS 1.3"
        case .webSockets: "WebSockets"
        case .zeroRTT: "0-RTT"
        case .ipGeolocation: "IP Geolocation"
        case .webP: "WebP Optimization"
        }
    }

    var description: LocalizedStringResource {
        switch self {
        case .alwaysUseHTTPS:
            "Redirect all requests to HTTPS at the edge."
        case .automaticHTTPSRewrites:
            "Rewrite mixed-content links to HTTPS when possible."
        case .developmentMode:
            "Bypass edge cache for up to 3 hours while making changes."
        case .alwaysOnline:
            "Serve archived content when the origin is offline."
        case .browserIntegrityCheck:
            "Challenge suspicious clients with malformed or missing browser headers."
        case .waf:
            "Enable Cloudflare's Web Application Firewall for this zone."
        case .botFightMode:
            "Block bots detected by Cloudflare's threat intelligence. Free plan feature."
        case .http3:
            "Serve eligible traffic over QUIC and HTTP/3 at the edge."
        case .tls13:
            "Allow visitors to negotiate TLS 1.3 with Cloudflare."
        case .webSockets:
            "Permit WebSocket connections through Cloudflare's edge."
        case .zeroRTT:
            "Resume compatible TLS sessions with 0-RTT data for lower latency."
        case .ipGeolocation:
            "Expose visitor geolocation headers to the origin."
        case .webP:
            "Automatically optimize compatible image delivery with WebP."
        }
    }
}

nonisolated enum ZoneToggleState: Equatable, Sendable {
    case value(Bool)
    /// The setting does not exist for this zone's plan or token.
    case unavailable(String)

    var isOn: Bool? {
        guard case .value(let isOn) = self else { return nil }
        return isOn
    }

    var unavailableMessage: String? {
        guard case .unavailable(let message) = self else { return nil }
        return message
    }
}

/// Since 2026-04-16 this setting only switches Under Attack Mode on or off. The other levels are kept
/// because Cloudflare still returns them, and turning the mode off restores the previous one.
nonisolated enum SecurityLevel: String, Sendable, ZoneSettingValue {
    case off
    case essentiallyOff = "essentially_off"
    case low
    case medium
    case high
    case underAttack = "under_attack"
}

nonisolated enum CacheLevel: String, CaseIterable, Identifiable, Sendable, ZoneSettingValue {
    case bypass
    case basic
    case simplified
    case aggressive

    var id: String { rawValue }

    var title: String {
        switch self {
        case .bypass: "Bypass"
        case .basic: "Basic"
        case .simplified: "Simplified"
        case .aggressive: "Aggressive"
        }
    }

    var description: LocalizedStringResource {
        switch self {
        case .bypass:
            "Cloudflare does not cache any responses."
        case .basic:
            "Cache only when there are no query strings in the URL."
        case .simplified:
            "Cache the same resource for all users regardless of query strings."
        case .aggressive:
            "Cache all static content, including responses with query strings."
        }
    }
}

nonisolated enum CloudflareSSLMode: String, CaseIterable, Identifiable, Sendable, ZoneSettingValue {
    case off
    case flexible
    case full
    case strict
    case originPull = "origin_pull"

    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .off: "Off"
        case .flexible: "Flexible"
        case .full: "Full"
        case .strict: "Full (Strict)"
        case .originPull: "Strict (SSL-Only Origin Pull)"
        }
    }
}

nonisolated enum MinimumTLSVersion: String, CaseIterable, Identifiable, Sendable, ZoneSettingValue {
    case v10 = "1.0"
    case v11 = "1.1"
    case v12 = "1.2"
    case v13 = "1.3"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .v10: "TLS 1.0"
        case .v11: "TLS 1.1"
        case .v12: "TLS 1.2"
        case .v13: "TLS 1.3"
        }
    }
}

nonisolated enum BrowserCacheTTL {
    private static let titles: [(seconds: Int, title: String)] = [
        (0, "Respect Existing Headers"),
        (1_800, "30 Minutes"),
        (3_600, "1 Hour"),
        (7_200, "2 Hours"),
        (10_800, "3 Hours"),
        (14_400, "4 Hours"),
        (28_800, "8 Hours"),
        (43_200, "12 Hours"),
        (86_400, "1 Day"),
        (172_800, "2 Days"),
        (259_200, "3 Days"),
        (345_600, "4 Days"),
        (432_000, "5 Days"),
        (691_200, "8 Days"),
        (1_382_400, "16 Days"),
        (2_073_600, "24 Days"),
        (2_678_400, "1 Month"),
        (5_356_800, "2 Months"),
        (16_070_400, "6 Months"),
        (31_536_000, "1 Year")
    ]

    static func title(for seconds: Int) -> String {
        titles.first { $0.seconds == seconds }?.title ?? "\(seconds) Seconds"
    }

    /// The selectable values, plus the current one when it was set to something else in the dashboard.
    static func options(including current: Int) -> [Int] {
        let options = titles.map(\.seconds)
        return options.contains(current) ? options : (options + [current]).sorted()
    }
}

nonisolated struct HSTSSettings: Sendable, Equatable {
    static let maxAgeOptions: [(seconds: Int, title: LocalizedStringResource)] = [
        (2_592_000, "1 Month"),
        (7_776_000, "3 Months"),
        (15_552_000, "6 Months"),
        (31_536_000, "1 Year")
    ]

    var enabled = false
    var maxAge = 0
    var includeSubdomains = false
    var preload = false
    var nosniff = false

    /// Browsers ignore HSTS with a max-age of zero, so turning it on starts at the shortest offered age.
    func settingEnabled(_ enabled: Bool) -> HSTSSettings {
        var copy = self
        copy.enabled = enabled
        if enabled, copy.maxAge == 0 {
            copy.maxAge = Self.maxAgeOptions[0].seconds
        }
        return copy
    }
}

extension HSTSSettings: ZoneSettingValue {
    nonisolated private static let headerKey = "strict_transport_security"

    nonisolated init?(settingValue: JSONValue) {
        guard let header = settingValue[Self.headerKey] else {
            self.init()
            return
        }
        self.init(
            enabled: header["enabled"]?.boolValue ?? false,
            maxAge: header["max_age"]?.intValue ?? 0,
            includeSubdomains: header["include_subdomains"]?.boolValue ?? false,
            preload: header["preload"]?.boolValue ?? false,
            nosniff: header["nosniff"]?.boolValue ?? false
        )
    }

    nonisolated var settingValue: JSONValue {
        .object([
            Self.headerKey: .object([
                "enabled": .bool(enabled),
                "max_age": .number(Double(maxAge)),
                "include_subdomains": .bool(includeSubdomains),
                "preload": .bool(preload),
                "nosniff": .bool(nosniff)
            ])
        ])
    }
}
