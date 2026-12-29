import Foundation

nonisolated enum SupportedDNSRecordType: String, CaseIterable, Identifiable, Hashable, Sendable {
    case a = "A"
    case aaaa = "AAAA"
    case caa = "CAA"
    case cert = "CERT"
    case cname = "CNAME"
    case dnskey = "DNSKEY"
    case ds = "DS"
    case https = "HTTPS"
    case loc = "LOC"
    case mx = "MX"
    case naptr = "NAPTR"
    case ns = "NS"
    case openpgpkey = "OPENPGPKEY"
    case ptr = "PTR"
    case smimea = "SMIMEA"
    case srv = "SRV"
    case sshfp = "SSHFP"
    case svcb = "SVCB"
    case tlsa = "TLSA"
    case txt = "TXT"
    case uri = "URI"

    var id: String { rawValue }

    var title: LocalizedStringResource {
        LocalizedStringResource(stringLiteral: rawValue)
    }

    var contentTitle: LocalizedStringResource {
        switch self {
        case .caa: "Tag"
        case .cert: "Certificate"
        case .dnskey: "Public Key"
        case .ds: "Digest"
        case .loc: "Coordinates"
        case .naptr: "Replacement"
        case .openpgpkey: "Public Key"
        case .smimea, .tlsa: "Certificate Association Data"
        case .sshfp: "Fingerprint"
        case .txt: "Value"
        case .uri: "Target URI"
        default: "Content"
        }
    }

    var guidance: LocalizedStringResource {
        switch self {
        case .a: "IPv4 address, for example 192.0.2.1."
        case .aaaa: "IPv6 address, for example 2001:db8::1."
        case .caa: "Use Tag for issue/issuewild/iodef and Value for the CA or contact value."
        case .cert: "Use Certificate for the base64 certificate payload."
        case .cname: "Canonical hostname target."
        case .dnskey: "DNSSEC key material. Fill Flags, Protocol, Algorithm, and Public Key."
        case .ds: "DNSSEC delegation signer. Fill Key Tag, Algorithm, Digest Type, and Digest."
        case .https: "HTTPS service binding. Fill Priority, Target, and optional parameters in Value."
        case .loc: "Location record content. Advanced users can paste Cloudflare-compatible LOC data."
        case .mx: "Mail exchanger hostname. Priority is required."
        case .naptr: "Fill Order, Preference, Flags, Service, Regexp, and Replacement."
        case .ns: "Authoritative nameserver hostname."
        case .openpgpkey: "OPENPGPKEY public key payload."
        case .ptr: "Pointer hostname."
        case .smimea: "Fill Usage, Selector, Matching Type, and certificate association data."
        case .srv: "Fill Priority, Weight, Port, and Target."
        case .sshfp: "Fill Algorithm, Fingerprint Type, and Fingerprint."
        case .svcb: "Service binding. Fill Priority, Target, and optional parameters in Value."
        case .tlsa: "Fill Usage, Selector, Matching Type, and certificate association data."
        case .txt: "TXT value. Quotes are not needed."
        case .uri: "Fill Priority, Weight, and Target URI."
        }
    }

    /// Whether the priority is a field of the record itself. Other types with a priority keep it in `data`.
    var supportsPriority: Bool {
        [.mx, .uri].contains(self)
    }

    /// Web records can be proxied through Cloudflare.
    var supportsProxied: Bool {
        [.a, .aaaa, .cname].contains(self)
    }

    var dataFields: [DNSRecordDataField] {
        switch self {
        case .caa:
            [
                .init(key: "flags", title: "Flags", placeholder: "0", valueKind: .integer),
                .init(key: "tag", title: "Tag", placeholder: "issue"),
                .init(key: "value", title: "Value", placeholder: "letsencrypt.org")
            ]
        case .cert:
            [
                .init(key: "type", title: "Certificate Type", placeholder: "1", valueKind: .integer),
                .init(key: "key_tag", title: "Key Tag", placeholder: "12345", valueKind: .integer),
                .init(key: "algorithm", title: "Algorithm", placeholder: "8", valueKind: .integer),
                .init(key: "certificate", title: "Certificate", placeholder: "Base64 certificate")
            ]
        case .dnskey:
            [
                .init(key: "flags", title: "Flags", placeholder: "257", valueKind: .integer),
                .init(key: "protocol", title: "Protocol", placeholder: "3", valueKind: .integer),
                .init(key: "algorithm", title: "Algorithm", placeholder: "13", valueKind: .integer),
                .init(key: "public_key", title: "Public Key", placeholder: "Base64 public key")
            ]
        case .ds:
            [
                .init(key: "key_tag", title: "Key Tag", placeholder: "12345", valueKind: .integer),
                .init(key: "algorithm", title: "Algorithm", placeholder: "13", valueKind: .integer),
                .init(key: "digest_type", title: "Digest Type", placeholder: "2", valueKind: .integer),
                .init(key: "digest", title: "Digest", placeholder: "Digest value")
            ]
        case .https, .svcb:
            [
                .init(key: "priority", title: "Priority", placeholder: "1", valueKind: .integer),
                .init(key: "target", title: "Target", placeholder: "."),
                .init(key: "value", title: "Value", placeholder: "alpn=h2 ipv4hint=192.0.2.1", isRequired: false)
            ]
        case .naptr:
            [
                .init(key: "order", title: "Order", placeholder: "100", valueKind: .integer),
                .init(key: "preference", title: "Preference", placeholder: "10", valueKind: .integer),
                .init(key: "flags", title: "Flags", placeholder: "U"),
                .init(key: "service", title: "Service", placeholder: "E2U+sip"),
                .init(key: "regexp", title: "Regexp", placeholder: "!^.*$!sip:info@example.com!", isRequired: false),
                .init(key: "replacement", title: "Replacement", placeholder: ".")
            ]
        case .smimea, .tlsa:
            [
                .init(key: "usage", title: "Usage", placeholder: "3", valueKind: .integer),
                .init(key: "selector", title: "Selector", placeholder: "1", valueKind: .integer),
                .init(key: "matching_type", title: "Matching Type", placeholder: "1", valueKind: .integer),
                .init(key: "certificate", title: "Certificate Association Data", placeholder: "Hex data")
            ]
        case .srv:
            [
                .init(key: "priority", title: "Priority", placeholder: "10", valueKind: .integer),
                .init(key: "weight", title: "Weight", placeholder: "5", valueKind: .integer),
                .init(key: "port", title: "Port", placeholder: "443", valueKind: .integer),
                .init(key: "target", title: "Target", placeholder: "server.example.com")
            ]
        case .sshfp:
            [
                .init(key: "algorithm", title: "Algorithm", placeholder: "4", valueKind: .integer),
                .init(key: "type", title: "Fingerprint Type", placeholder: "2", valueKind: .integer),
                .init(key: "fingerprint", title: "Fingerprint", placeholder: "Fingerprint")
            ]
        case .uri:
            [
                .init(key: "weight", title: "Weight", placeholder: "1", valueKind: .integer),
                .init(key: "target", title: "Target URI", placeholder: "https://example.com/")
            ]
        default:
            []
        }
    }

    var usesStructuredData: Bool {
        dataFields.isEmpty == false
    }
}

nonisolated struct DNSRecordDataField: Identifiable, Sendable {
    enum ValueKind: Sendable {
        case string
        case integer
    }

    let key: String
    let title: LocalizedStringResource
    let placeholder: String
    let valueKind: ValueKind
    let isRequired: Bool

    init(
        key: String,
        title: LocalizedStringResource,
        placeholder: String,
        valueKind: ValueKind = .string,
        isRequired: Bool = true
    ) {
        self.key = key
        self.title = title
        self.placeholder = placeholder
        self.valueKind = valueKind
        self.isRequired = isRequired
    }

    var id: String { key }
}
