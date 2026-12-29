import Foundation
import Testing
@testable import CFPanel

struct DNSRecordTests {
    private func record(_ fields: String) throws -> DNSRecord {
        try decode(#"{"id":"r1","name":"_sip._tcp.example.com",\#(fields)}"#)
    }

    /// Grouped numbers ("5,060") made every record with a port above 999 impossible to save.
    @Test func keepsStructuredNumbersEditable() throws {
        let record = try record(#""type":"SRV","ttl":1,"data":{"priority":10,"weight":5,"port":5060,"target":"sip.example.com"}"#)
        let draft = DNSRecordDraft(record: record)
        #expect(draft.data["port"] == "5060")
        #expect(draft.validationError == nil)
        #expect(draft.requestPayload["data"] == .object([
            "priority": .number(10), "weight": .number(5), "port": .number(5060), "target": .string("sip.example.com")
        ]))
        #expect(draft.requestPayload["content"] == nil)
        #expect(draft.requestPayload["priority"] == nil)
    }

    /// URI records keep the priority next to `data`, unlike SRV.
    @Test func keepsThePriorityOfURIRecords() throws {
        let record = try record(#""type":"URI","ttl":1,"priority":20,"data":{"weight":1,"target":"https://example.com/"}"#)
        var draft = DNSRecordDraft(record: record)
        #expect(draft.validationError == nil)
        #expect(draft.requestPayload["priority"] == .number(20))
        #expect(draft.requestPayload["data"] == .object(["weight": .number(1), "target": .string("https://example.com/")]))

        draft.priority = -1
        #expect(draft.validationError == "Priority must be zero or greater.")
    }

    /// An update replaces the whole record.
    @Test func sendsBackFieldsTheEditorDoesNotShow() throws {
        let record = try record("""
        "type":"CNAME","content":"target.example.com","ttl":600,"proxied":false,"comment":"note",
        "tags":["owner:web"],"settings":{"flatten_cname":true},"modified_on":"2024-01-01T05:20:00.12345Z"
        """)
        var draft = DNSRecordDraft(record: record)
        draft.content = " other.example.com "
        #expect(draft.requestPayload == .object([
            "type": .string("CNAME"),
            "name": .string("_sip._tcp.example.com"),
            "content": .string("other.example.com"),
            "ttl": .number(600),
            "proxied": .bool(false),
            "comment": .string("note"),
            "tags": .array([.string("owner:web")]),
            "settings": .object(["flatten_cname": .bool(true)])
        ]))
        #expect(record.modifiedOn != nil)
    }

    @Test func leavesOutEmptyOptionalFields() throws {
        let record = try record(#""type":"TXT","content":"v=spf1","ttl":1,"tags":[],"settings":{},"comment":null"#)
        #expect(DNSRecordDraft(record: record).requestPayload.objectValue?.keys.sorted() == ["content", "name", "ttl", "type"])
    }

    @Test func validatesRequiredFields() {
        var draft = DNSRecordDraft()
        #expect(draft.validationError != nil)
        draft.name = "www"
        #expect(draft.validationError != nil)
        draft.content = "192.0.2.1"
        #expect(draft.validationError == nil)

        draft.type = .srv
        draft.data = ["priority": "1", "weight": "1", "port": "http", "target": "a"]
        #expect(draft.validationError?.contains("must be a number") == true)
    }

    @Test func filtersEveryRecordTypeSomewhere() throws {
        let srv = try record(#""type":"SRV","ttl":1"#)
        let txt = try record(#""type":"txt","ttl":1"#)
        #expect(DNSRecordTypeFilter(selecting: srv) == .other)
        #expect(DNSRecordTypeFilter.other.matches(srv))
        #expect(DNSRecordTypeFilter.txt.matches(txt))
        #expect(DNSRecordTypeFilter.other.matches(txt) == false)
        #expect(DNSRecordTypeFilter.all.matches(srv))
    }

    @Test func countsRecordsThatNeedAttention() throws {
        let summary = DNSRiskSummary(records: [
            try decode(#"{"id":"1","name":"*.example.com","type":"A","content":"192.0.2.1","proxied":false}"#),
            try decode(#"{"id":"2","name":"example.com","type":"A","content":"192.0.2.1","proxied":true}"#),
            try decode(#"{"id":"3","name":"example.com","type":"NEWTYPE"}"#)
        ])
        #expect(summary.dnsOnlyWebRecords == 1)
        #expect(summary.wildcardRecords == 1)
        #expect(summary.unsupportedRecords == 1)
    }

    @Test func offersTheCurrentTTL() {
        #expect(TTLSelection.options(including: 600).contains(600))
        #expect(TTLSelection.options(including: 300) == TTLSelection.options(including: 1))
    }
}

struct ZoneModelTests {
    @Test func toleratesValuesFromTheFuture() throws {
        let details: CloudflareZoneDetails = try decode("""
        {"id":"z","name":"a.example","status":"active","type":"quantum","paused":true,"account":{"id":"1","name":"Acme"}}
        """)
        #expect(details.type == nil)
        #expect(details.isPaused)
        #expect(details.accountName == "Acme")
        #expect(details.nameServers.isEmpty)

        let settings: ZoneDNSSettings = try decode(#"{"zone_mode":"new_mode","flatten_all_cnames":true}"#)
        #expect(settings.zoneMode == nil)
        #expect(settings.flattenAllCNAMES)
    }

    @Test func mapsSettingValues() {
        #expect(Bool(settingValue: .string("on")) == true)
        #expect(Bool(settingValue: .string("off")) == false)
        #expect(Bool(settingValue: .string("open")) == nil)
        #expect(true.settingValue == .string("on"))
        #expect(Int(settingValue: .number(14400)) == 14400)
        #expect(CloudflareSSLMode(settingValue: .string("origin_pull")) == .originPull)
        #expect(CloudflareSSLMode(settingValue: .string("new")) == nil)
    }

    @Test func usesTheDocumentedWebSocketSettingID() {
        #expect(ZoneToggle.webSockets.rawValue == "websockets")
    }

    @Test func roundTripsHSTS() throws {
        let value: JSONValue = try decode("""
        {"strict_transport_security":{"enabled":true,"max_age":31536000,"include_subdomains":true,"preload":false,"nosniff":true}}
        """)
        let settings = try #require(HSTSSettings(settingValue: value))
        #expect(settings.maxAge == 31_536_000)
        #expect(settings.settingValue == value)

        let body = try JSONEncoder().encode(value)
        #expect(String(data: body, encoding: .utf8)?.contains(#""max_age":31536000"#) == true)
    }

    @Test func enablingHSTSUsesAnEffectiveMaxAge() {
        #expect(HSTSSettings().settingEnabled(true).maxAge == 2_592_000)
        #expect(HSTSSettings(enabled: false, maxAge: 7_776_000).settingEnabled(true).maxAge == 7_776_000)
        #expect(HSTSSettings(enabled: true, maxAge: 7_776_000).settingEnabled(false).maxAge == 7_776_000)
    }

    @Test func offersTheCurrentBrowserCacheTTL() {
        #expect(BrowserCacheTTL.options(including: 60).contains(60))
        #expect(BrowserCacheTTL.title(for: 60) == "60 Seconds")
        #expect(BrowserCacheTTL.title(for: 14_400) == "4 Hours")
    }
}

struct RulesModelTests {
    @Test func decodesRulesetWithoutRules() throws {
        let ruleset: CloudflareRuleset = try decode(#"{"id":"rs","name":"default","kind":"future","phase":"http_new_phase","version":"1"}"#)
        #expect(ruleset.rules.isEmpty)
        #expect(ruleset.kind == "future")
    }

    @Test func updateKeepsFieldsTheAppDoesNotKnow() throws {
        let rule: CloudflareRule = try decode("""
        {"id":"r1","version":"3","action":"block","expression":"true","enabled":true,"last_updated":"2024-01-01T00:00:00Z",
         "categories":["a"],"ratelimit":{"period":10},"logging":{"enabled":true}}
        """)
        #expect(rule.updatePayload(enabled: false) == .object([
            "action": .string("block"),
            "expression": .string("true"),
            "enabled": .bool(false),
            "ratelimit": .object(["period": .number(10)]),
            "logging": .object(["enabled": .bool(true)])
        ]))
    }

    @Test func removesRule() throws {
        let ruleset: CloudflareRuleset = try decode("""
        {"id":"rs","name":"n","rules":[{"id":"1","action":"block"},{"id":"2","action":"execute","action_parameters":{"id":"managed"},"enabled":false}]}
        """)
        #expect(ruleset.enabledRuleCount == 1)
        #expect(ruleset.rules[1].executedRulesetID == "managed")
        #expect(ruleset.removingRule(id: "1").rules.map(\.id) == ["2"])
    }
}

struct PlatformModelTests {
    @Test func readsQueueSettings() throws {
        let queue: CloudflareQueue = try decode("""
        {"queue_id":"q","queue_name":"jobs","settings":{"delivery_delay":5,"message_retention_period":345600},
         "producers":[{"type":"worker","script":"api"},{"type":"r2_bucket","bucket_name":"files"}],
         "consumers":[{"type":"worker","script_name":"jobs-worker","dead_letter_queue":"dead",
                       "settings":{"batch_size":10,"max_retries":3,"max_wait_time_ms":5000}}]}
        """)
        #expect(queue.delayTitle == "5s")
        #expect(queue.retentionTitle == "96h")
        #expect(queue.producers.map(\.title) == ["api", "files"])
        #expect(queue.consumers.first?.title == "jobs-worker")
        #expect(queue.consumers.first?.details == "5s timeout  ·  3 retries  ·  DLQ dead")
    }

    @Test func readsPagesLogLines() throws {
        let logs: PagesDeploymentLogs = try decode("""
        {"data":[{"line":"Cloning repository...","ts":"2021-04-20T19:35:29.0749819Z"},{"line":"","ts":"2021-04-20T19:35:30Z"},
                 {"line":"","ts":"2021-04-20T19:35:30Z"}],"total":3}
        """)
        #expect(logs.lines.map(\.text) == ["Cloning repository...", "", ""])
        #expect(Set(logs.lines.map(\.id)).count == 3)
        #expect(logs.lines.first?.timestamp != nil)
    }

    @Test func showsWorkerTrafficShareAsPercentage() throws {
        let deployment: WorkerDeployment = try decode("""
        {"id":"d","versions":[{"version_id":"v1","percentage":100},{"version_id":"v2","percentage":0.5}],
         "annotations":{"workers/message":"Fix","workers/triggered_by":"upload"}}
        """)
        #expect(deployment.versions[0].trafficShare == 1.0.formatted(.percent))
        #expect(deployment.versions[1].trafficShare == 0.005.formatted(.percent.precision(.fractionLength(1))))
        #expect(deployment.annotations?.message == "Fix")
    }

    @Test func readsAuditLogEntries() throws {
        let entry: AuditLogEntry = try decode("""
        {"id":"1","action":{"type":"update","result":"success","time":"2026-01-02T03:04:05.678Z"},
         "actor":{"context":"api_token","ip_address":"192.0.2.1","token_name":"CI"},
         "resource":{"id":"r","type":"dns_records","product":"dns"},"raw":{"method":"PATCH"}}
        """)
        #expect(entry.action?.time != nil)
        #expect(entry.actorTitle == "CI")
        #expect(entry.interfaceTitle == "Api Token")
        #expect(entry.resourceTitle == "Dns · Dns Records")
    }

    @Test func readsEmailRoutingDNSInBothFormats() throws {
        let list: EmailRoutingDNSStatus = try decode(#"[{"type":"MX","name":"a.example","content":"route1.mx.cloudflare.net","ttl":1,"priority":12}]"#)
        #expect(list.records.count == 1)
        #expect(list.issues.isEmpty)

        let object: EmailRoutingDNSStatus = try decode("""
        {"errors":[{"code":"mx.missing","missing":{"type":"MX","name":"a.example","content":"route1.mx.cloudflare.net"}}],"record":[]}
        """)
        #expect(object.issues.count == 1)

        let incomplete: EmailRoutingDNSStatus = try decode(#"[{"type":"TXT","name":"a.example"},{"type":"MX","content":"route1"}]"#)
        #expect(incomplete.records.count == 2)
    }

    /// `tls_1_3` has a third value that also means "on".
    @Test(arguments: [("on", true), ("off", false), ("zrt", true), ("later", nil)] as [(String, Bool?)])
    func readsToggleValues(text: String, expected: Bool?) {
        #expect(Bool(settingValue: .string(text)) == expected)
    }

    @Test func summarizesPagesEnvironments() throws {
        let deployments: [PagesDeployment] = try decode("""
        [{"id":"2","environment":"production","latest_stage":{"name":"deploy","status":"failure"}},
         {"id":"1","environment":"production","latest_stage":{"name":"deploy","status":"success"}}]
        """)
        let summary = PagesEnvironmentSummary(title: "Production", deployments: deployments)
        #expect(summary.badgeText == "Failed")
        #expect(summary.operationalNotes.map(\.severity) == [.critical])
        #expect(deployments[1].canRollback)
        #expect(deployments[0].canRollback == false)
    }

    @Test func formatsDurations() {
        #expect(WorkersUsageCard.duration(milliseconds: 1_500) == 1.5.formatted() + " s")
        #expect(WorkersUsageCard.duration(milliseconds: 12.34) == 12.3.formatted() + " ms")
    }
}

struct KVEditingTests {
    @Test func previewDoesNotSplitCharacters() {
        // Three-byte characters never end exactly at the limit.
        let text = String(repeating: "云", count: KVValueSnapshot.previewByteLimit / 3 + 10)
        let snapshot = KVValueSnapshot(data: Data(text.utf8), metadata: nil, contentType: nil, expiration: nil)
        #expect(snapshot.isBinary == false)
        #expect(snapshot.isTruncated)
        #expect(snapshot.isEditable == false)
        #expect(text.hasPrefix(snapshot.value))
    }

    @Test func recognizesBinaryValues() {
        let snapshot = KVValueSnapshot(data: Data([0xFF, 0xFE, 0x00]), metadata: .null, contentType: nil, expiration: nil)
        #expect(snapshot.isBinary)
        #expect(snapshot.isEditable == false)
        #expect(snapshot.metadata == nil)
    }

    @Test func rejectsUnreadableTTLInsteadOfStoringForever() {
        var draft = KVKeyDraft()
        draft.key = "k"
        draft.expirationMode = .ttl
        for text in ["", "1h", "59"] {
            draft.ttlText = text
            #expect(throws: CloudflareAPIError.self) { try draft.validated() }
        }
        draft.ttlText = " 3600 "
        #expect(throws: Never.self) { try draft.validated() }
    }

    @Test func keepsTheKeyOfAnExistingEntry() throws {
        let snapshot = KVValueSnapshot(data: Data("v".utf8), metadata: .object(["a": .number(1)]), contentType: nil, expiration: nil)
        let write = try KVKeyDraft(key: " padded ", snapshot: snapshot, expiration: nil).validated()
        #expect(write == KVWrite(key: " padded ", value: "v", metadata: .object(["a": .number(1)]), expiration: nil))
    }

    @Test func validatesBulkInput() throws {
        let entries = try KVBulkMode.entries(from: #"[{"key":"a","value":"1","expiration_ttl":3600}]"#)
        #expect(entries.map(\.key) == ["a"])
        #expect(throws: CloudflareAPIError.self) { try KVBulkMode.entries(from: "[]") }
        #expect(throws: CloudflareAPIError.self) { try KVBulkMode.entries(from: #"[{"key":"","value":"1"}]"#) }
        #expect(throws: CloudflareAPIError.self) { try KVBulkMode.entries(from: #"[{"key":"a","value":"1","expiration_ttl":5}]"#) }
        #expect(try KVBulkMode.keys(from: " a \n\n b\n") == ["a", "b"])
        #expect(throws: CloudflareAPIError.self) { try KVBulkMode.keys(from: " \n ") }
    }
}

struct FormattingTests {
    @Test(arguments: [(999, "999"), (123_456, "123k"), (1_234_567, "1.23m"), (12_345_678, "12.3m")])
    func abbreviatesLargeNumbers(value: Int, expected: String) {
        #expect(value.compactAbbreviated == expected.replacingOccurrences(of: ".", with: Locale.current.decimalSeparator ?? "."))
    }

    @Test func sortsNewestFirstWithUndatedLast() {
        let dates: [Date?] = [nil, .distantPast.addingTimeInterval(1), Date(), .distantPast.addingTimeInterval(2)]
        let sorted = dates.enumerated().sorted(byNewest: \.element).map(\.offset)
        #expect(sorted == [2, 3, 1, 0])
    }
}
