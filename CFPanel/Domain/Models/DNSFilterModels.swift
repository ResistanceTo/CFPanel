import Foundation

nonisolated struct DNSRecordFilter: Equatable, Sendable {
    var searchText = ""
    var type: DNSRecordTypeFilter = .all
    var exposure: DNSProxyFilter = .all
    var scope: DNSRiskFilter = .all

    func matches(_ record: DNSRecord) -> Bool {
        type.matches(record) && exposure.matches(record) && scope.matches(record) && matchesSearch(record)
    }

    private func matchesSearch(_ record: DNSRecord) -> Bool {
        searchText.isEmpty
            || record.name.localizedStandardContains(searchText)
            || record.type.localizedStandardContains(searchText)
            || record.summary.localizedStandardContains(searchText)
            || record.comment?.localizedStandardContains(searchText) == true
    }
}

/// The raw value of each specific case is the record type it selects.
nonisolated enum DNSRecordTypeFilter: String, CaseIterable, Identifiable, Sendable {
    case all
    case a = "A"
    case aaaa = "AAAA"
    case cname = "CNAME"
    case mx = "MX"
    case txt = "TXT"
    case other

    init(selecting record: DNSRecord) {
        self = DNSRecordTypeFilter(rawValue: record.type) ?? .other
    }

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: "All Types"
        case .other: "Other"
        case .a, .aaaa, .cname, .mx, .txt: rawValue
        }
    }

    func matches(_ record: DNSRecord) -> Bool {
        self == .all || self == DNSRecordTypeFilter(selecting: record)
    }
}

nonisolated enum DNSProxyFilter: String, CaseIterable, Identifiable, Sendable {
    case all
    case proxied
    case dnsOnly

    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .all: "All Exposure"
        case .proxied: "Proxied"
        case .dnsOnly: "DNS Only"
        }
    }

    func matches(_ record: DNSRecord) -> Bool {
        switch self {
        case .all: true
        case .proxied: record.proxied == true
        case .dnsOnly: record.proxied == false
        }
    }
}

nonisolated enum DNSRiskFilter: String, CaseIterable, Identifiable, Sendable {
    case all
    case attentionOnly

    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .all: "All Records"
        case .attentionOnly: "Attention Only"
        }
    }

    func matches(_ record: DNSRecord) -> Bool {
        self == .all || record.needsAttention
    }
}

nonisolated struct DNSRiskSummary: Sendable, Equatable {
    var dnsOnlyWebRecords = 0
    var wildcardRecords = 0
    var unsupportedRecords = 0

    init(records: [DNSRecord] = []) {
        for record in records {
            dnsOnlyWebRecords += record.isDNSOnlyWebRecord ? 1 : 0
            wildcardRecords += record.isWildcard ? 1 : 0
            unsupportedRecords += record.supportedType == nil ? 1 : 0
        }
    }

    var totalAttentionItems: Int {
        dnsOnlyWebRecords + wildcardRecords + unsupportedRecords
    }
}
