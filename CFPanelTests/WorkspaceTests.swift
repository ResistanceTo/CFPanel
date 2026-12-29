import Foundation
import Testing
@testable import CFPanel

struct ResourceLoaderTests {
    private enum Key { case one, two }

    @Test func loadsOnceUntilReset() async throws {
        let loader = ResourceLoader<Key>()
        var count = 0
        try await loader.load(.one) { count += 1 }
        try await loader.load(.one) { count += 1 }
        #expect(count == 1)
        try await loader.load(.one, force: true) { count += 1 }
        loader.forget(.one)
        try await loader.load(.one) { count += 1 }
        loader.reset()
        try await loader.load(.one) { count += 1 }
        #expect(count == 4)
    }

    @Test func sharesLoadInFlight() async throws {
        let loader = ResourceLoader<Key>()
        let gate = Gate()
        var count = 0
        let first = Task { try await loader.load(.one) { count += 1; await gate.pass() } }
        await gate.waitForArrival()
        #expect(loader.isActive)
        let second = Task { try await loader.load(.one) { count += 1 } }
        await Task.yield()
        await gate.open()
        try await first.value
        try await second.value
        #expect(count == 1)
        #expect(loader.isActive == false)
    }

    @Test func failedLoadCanBeTriedAgain() async throws {
        let loader = ResourceLoader<Key>()
        await #expect(throws: CloudflareAPIError.rateLimited) {
            try await loader.load(.one) { throw CloudflareAPIError.rateLimited }
        }
        #expect(loader.failures == [.one: CloudflareAPIError.rateLimited.localizedDescription])

        var count = 0
        try await loader.load(.one) { count += 1 }
        #expect(count == 1)
        #expect(loader.failures.isEmpty)
    }

    /// Leaving a screen or a zone is not a failure the user should read about.
    @Test func cancelledLoadIsNotAFailure() async {
        let loader = ResourceLoader<Key>()
        await #expect(throws: CancellationError.self) {
            try await loader.load(.one) { throw CancellationError() }
        }
        #expect(loader.failures.isEmpty)
    }
}

struct ScreenLoaderTests {
    @Test func resetIgnoresTheLoadInFlight() async {
        let loader = ScreenLoader<String>()
        let gate = Gate()
        let load = Task { await loader.load { await gate.pass(); return "old filter" } }
        await gate.waitForArrival()
        loader.reset()
        await gate.open()
        await load.value
        #expect(loader.value == nil)
        #expect(loader.isLoading == false)

        await loader.load { "new filter" }
        #expect(loader.value == "new filter")
    }
}

struct WorkspaceTests {
    @Test func keepsSelectedZoneWhenRefreshing() async throws {
        let workspace = try await Workspace.signedIn(to: StubServer { _ in .zones })
        #expect(workspace.selectedZone?.name == "a.example")
        workspace.selectZone("b")
        try await workspace.loadZones(preferredZoneID: "a")
        #expect(workspace.selectedZoneID == "b")
        workspace.selectZone("unknown")
        #expect(workspace.selectedZoneID == "b")
    }

    /// The zone was removed from the account, so data of the old zone must not stay on screen.
    @Test func resetsZoneStateWhenTheSelectedZoneDisappears() async throws {
        let zoneRequests = Counter()
        let server = StubServer { request in
            guard request.path == "/zones" else {
                return .result(#"[{"id":"r","name":"a.example","type":"A","content":"192.0.2.1"}]"#)
            }
            return zoneRequests.next() == 1 ? .zones : .result(#"[{"id":"b","name":"b.example","status":"active"}]"#)
        }
        let workspace = try await Workspace.signedIn(to: server)
        let dns = DNSViewModel(workspace: workspace)
        await dns.loadRecords()
        #expect(dns.records.count == 1)

        try await workspace.loadZones(preferredZoneID: "a")
        #expect(workspace.selectedZoneID == "b")
        #expect(dns.records.isEmpty)
    }

    /// Switching sites while a request is running must neither show the old site's data under the new
    /// one, nor mark the new site as loaded.
    @Test func dropsResponsesOfThePreviousZone() async throws {
        let gate = Gate()
        let server = StubServer { request in
            switch request.path {
            case "/zones/a/dns_records":
                await gate.pass()
                return .result(#"[{"id":"a1","name":"a.example","type":"A","content":"192.0.2.1"}]"#)
            case "/zones/b/dns_records":
                return .result(#"[{"id":"b1","name":"b.example","type":"A","content":"192.0.2.2"}]"#)
            default:
                return .zones
            }
        }
        let shell = ShellRecorder()
        let workspace = try await Workspace.signedIn(to: server, shell: shell)
        let dns = DNSViewModel(workspace: workspace)

        async let staleLoad: Void = dns.loadRecords()
        await gate.waitForArrival()
        workspace.selectZone("b")
        await gate.open()
        await staleLoad
        #expect(dns.records.isEmpty)

        await dns.loadRecords()
        #expect(dns.records.map(\.id) == ["b1"])
        #expect(shell.errors.isEmpty)
        #expect(shell.loggedFailures.allSatisfy { $0.isCancellation })
    }

    /// The change was made, so the user hears about it, but the new site keeps its own state.
    @Test func appliesChangesOnlyToTheZoneTheyWereMadeFor() async throws {
        let gate = Gate()
        let server = StubServer { request in
            guard request.path.contains("/settings/") else { return .zones }
            if request.method == "PATCH" {
                await gate.pass()
                return .result(#"{"id":"security_level","value":"under_attack"}"#)
            }
            return .result(#"{"id":"security_level","value":"medium"}"#)
        }
        let shell = ShellRecorder()
        let workspace = try await Workspace.signedIn(to: server, shell: shell)
        let security = SecurityViewModel(workspace: workspace)
        await security.loadSecurityLevel()

        async let change: Void = security.setUnderAttackMode(true)
        await gate.waitForArrival()
        workspace.selectZone("b")
        await security.loadSecurityLevel()
        await gate.open()
        await change

        #expect(server.requests.last { $0.method == "PATCH" }?.path == "/zones/a/settings/security_level")
        #expect(security.isUnderAttackModeEnabled == false)
        #expect(shell.notices.count == 1)
    }

    @Test func switchingZonesKeepsAccountCatalogs() async throws {
        let server = StubServer { request in
            request.path == "/zones" ? .zones : .result(#"[{"id":"n","title":"Namespace"}]"#)
        }
        let workspace = try await Workspace.signedIn(to: server)
        let services = DataServicesViewModel(workspace: workspace)
        await services.kvNamespaces.refresh()
        workspace.selectZone("b")
        await services.kvNamespaces.refresh()
        #expect(services.kvNamespaces.items.count == 1)
        #expect(server.requests(to: "/accounts/\(testAccountID)/storage/kv/namespaces").count == 1)

        workspace.end()
        #expect(services.kvNamespaces.items.isEmpty)
    }

    @Test func catalogExplainsFailureAndRecovers() async throws {
        let attempts = Counter()
        let server = StubServer { request in
            guard request.path != "/zones" else { return .zones }
            return attempts.next() == 1 ? .failure(403, message: "No access") : .result("[]")
        }
        let services = DataServicesViewModel(workspace: try await .signedIn(to: server))
        await services.queues.refresh()
        #expect(services.queues.statusMessage == "HTTP 403: [1000] No access")
        await services.queues.refresh()
        #expect(services.queues.statusMessage == "No Queues found.")
    }
}

struct ZoneSettingsTests {
    @Test func reportsMissingSettingsPerToggle() async throws {
        let server = StubServer { request in
            switch request.path {
            case "/zones": .zones
            case "/zones/a/settings/browser_check": .result(#"{"id":"browser_check","value":"on"}"#)
            case "/zones/a/settings/waf": .result(#"{"id":"waf","value":"off"}"#)
            default: .failure(400, message: "Undefined zone setting: bot_fight_mode")
            }
        }
        let settings = ZoneSettingsViewModel(workspace: try await .signedIn(to: server))
        await settings.loadToggles(ZoneToggle.security)
        #expect(settings.toggles[.browserIntegrityCheck] == .value(true))
        #expect(settings.toggles[.waf] == .value(false))
        #expect(settings.toggles[.botFightMode]?.unavailableMessage != nil)

        await settings.loadToggles(ZoneToggle.security)
        #expect(server.requests.count == 4)
    }

    /// A failed read must not look like "off", must not hide the settings that were read, and is repeated.
    @Test func failedSettingIsReportedOnItsOwn() async throws {
        let isFixed = Counter()
        let server = StubServer { request in
            switch request.path {
            case "/zones": .zones
            case "/zones/a/settings/webp" where isFixed.count == 0: .failure(403, message: "No access")
            default: .result(#"{"id":"x","value":"on"}"#)
            }
        }
        let settings = ZoneSettingsViewModel(workspace: try await .signedIn(to: server))
        await settings.loadToggles(ZoneToggle.edge)
        #expect(settings.toggles[.webP] == nil)
        #expect(settings.failure(of: .toggle(.webP)) == "HTTP 403: [1000] No access")
        #expect(settings.toggles.count == ZoneToggle.edge.count - 1)

        isFixed.next()
        await settings.loadToggles(ZoneToggle.edge)
        #expect(settings.toggles.values.allSatisfy { $0 == .value(true) })
        #expect(settings.toggles.count == ZoneToggle.edge.count)
        #expect(settings.failure(of: .toggle(.webP)) == nil)
        #expect(server.requests(to: "/zones/a/settings/webp").count == 2)
        #expect(server.requests(to: "/zones/a/settings/http3").count == 1)
    }

    @Test func encryptionSettingsLoadIndependently() async throws {
        let server = StubServer { request in
            switch request.path {
            case "/zones": .zones
            case "/zones/a/settings/ssl": .result(#"{"value":"strict"}"#)
            default: .failure(500)
            }
        }
        let settings = ZoneSettingsViewModel(workspace: try await .signedIn(to: server))
        await settings.loadTLS()
        #expect(settings.sslMode == .strict)
        #expect(settings.failure(of: .sslMode) == nil)
        #expect(settings.minimumTLSVersion == nil)
        #expect(settings.failure(of: .minimumTLSVersion) != nil)
        #expect(settings.failure(of: .hsts) != nil)
    }

    @Test func overlappingPagesRequestOnlyWhatIsMissing() async throws {
        let server = StubServer { request in
            request.path == "/zones" ? .zones : .result(#"{"id":"x","value":"on"}"#)
        }
        let settings = ZoneSettingsViewModel(workspace: try await .signedIn(to: server))
        await settings.loadToggles(ZoneToggle.https)
        await settings.loadToggles(ZoneToggle.traffic)
        let paths = server.requests.map(\.path).filter { $0 != "/zones" }
        #expect(Set(paths).count == 4)
        #expect(paths.count == 4)
    }

    @Test func updatesHSTSWithoutLosingOtherFields() async throws {
        let server = StubServer { request in
            switch (request.method, request.path) {
            case ("PATCH", _):
                let value = request.json?["value"] ?? .null
                return .result(#"{"id":"security_header","value":\#(value.prettyPrintedString)}"#)
            case (_, "/zones"):
                return .zones
            case (_, "/zones/a/settings/security_header"):
                return .result(#"{"value":{"strict_transport_security":{"enabled":false,"max_age":0,"nosniff":true}}}"#)
            case (_, "/zones/a/settings/ssl"):
                return .result(#"{"value":"strict"}"#)
            case (_, "/zones/a/settings/min_tls_version"):
                return .result(#"{"value":"1.2"}"#)
            default:
                return .result(#"{"value":"on"}"#)
            }
        }
        let settings = ZoneSettingsViewModel(workspace: try await .signedIn(to: server))
        await settings.loadTLS()
        #expect(settings.sslMode == .strict)
        await settings.updateHSTS { $0.settingEnabled(true) }
        #expect(settings.hsts == HSTSSettings(enabled: true, maxAge: 2_592_000, nosniff: true))
        // Reloading the page must not reset what the other requests loaded.
        await settings.loadTLS(force: true)
        #expect(settings.hsts?.nosniff == true)
    }
}

struct SecurityTests {
    @Test func turningOffUnderAttackModeRestoresThePreviousLevel() async throws {
        let server = StubServer { request in
            if request.path == "/zones" { return .zones }
            let value = request.json?["value"]?.stringValue ?? "high"
            return .result(#"{"id":"security_level","value":"\#(value)"}"#)
        }
        let security = SecurityViewModel(workspace: try await .signedIn(to: server))
        #expect(security.isUnderAttackModeEnabled == nil)
        await security.loadSecurityLevel()
        await security.setUnderAttackMode(true)
        #expect(security.isUnderAttackModeEnabled == true)
        await security.setUnderAttackMode(false)
        #expect(security.isUnderAttackModeEnabled == false)
        let sent = server.requests.filter { $0.method == "PATCH" }.map { $0.json?["value"]?.stringValue }
        #expect(sent == ["under_attack", "high"])
    }

    @Test func failureIsReportedAndKeepsTheKnownState() async throws {
        let server = StubServer { request in
            if request.path == "/zones" { return .zones }
            return request.method == "PATCH" ? .failure(403) : .result(#"{"value":"medium"}"#)
        }
        let shell = ShellRecorder()
        let security = SecurityViewModel(workspace: try await .signedIn(to: server, shell: shell))
        await security.loadSecurityLevel()
        await security.setUnderAttackMode(true)
        #expect(security.isUnderAttackModeEnabled == false)
        #expect(shell.errors.count == 1)
        #expect(shell.notices.isEmpty)
    }

    /// The control offers "enable" when the state cannot be read, so the failure has to be known.
    @Test func canEnableUnderAttackModeWithoutKnowingTheState() async throws {
        let server = StubServer { request in
            if request.path == "/zones" { return .zones }
            return request.method == "PATCH" ? .result(#"{"value":"under_attack"}"#) : .failure(403)
        }
        let security = SecurityViewModel(workspace: try await .signedIn(to: server))
        await security.loadSecurityLevel()
        #expect(security.isUnderAttackModeEnabled == nil)
        #expect(security.loadFailure != nil)
        await security.setUnderAttackMode(true)
        #expect(security.isUnderAttackModeEnabled == true)
    }

    @Test func acceptsOnlyURLsOfTheZone() throws {
        let urls = try SecurityViewModel.validatedPurgeURLs(
            in: " https://a.example/x \n\nhttp://cdn.A.example/y",
            zoneName: "a.example"
        )
        #expect(urls == ["https://a.example/x", "http://cdn.A.example/y"])

        for text in ["", "a.example/x", "ftp://a.example/x", "https://nota.example/x", "https://a.example.evil.com/"] {
            #expect(throws: CloudflareAPIError.self) {
                try SecurityViewModel.validatedPurgeURLs(in: text, zoneName: "a.example")
            }
        }
        let many = (0 ... SecurityViewModel.maxPurgeURLCount).map { "https://a.example/\($0)" }.joined(separator: "\n")
        #expect(throws: CloudflareAPIError.self) {
            try SecurityViewModel.validatedPurgeURLs(in: many, zoneName: "a.example")
        }
    }
}

struct FeatureViewModelTests {
    @Test func dashboardKeepsEachRangeApart() async throws {
        let server = StubServer { request in
            guard request.path == "/graphql" else { return .zones }
            let isHourly = request.json?["query"]?.stringValue?.contains("httpRequests1hGroups") == true
            return .json("""
            {"data":{"viewer":{"zones":[{"totals":[{"sum":{"requests":\(isHourly ? 24 : 7)}}],
              "series":[{"sum":{"requests":1},"dimensions":{"timeslot":"2026-01-01"}}]}]}}}
            """)
        }
        let workspace = try await Workspace.signedIn(to: server)
        let dashboard = DashboardViewModel(workspace: workspace)
        await dashboard.loadTraffic(.last24Hours)
        #expect(dashboard.snapshot(for: .last7Days) == nil)
        await dashboard.loadTraffic(.last7Days)
        await dashboard.loadTraffic(.last24Hours)
        #expect(dashboard.snapshot(for: .last24Hours)?.totalRequests == 24)
        #expect(dashboard.snapshot(for: .last7Days)?.totalRequests == 7)
        #expect(server.requests(to: "/graphql").count == 2)

        workspace.selectZone("b")
        #expect(dashboard.snapshot(for: .last24Hours) == nil)
    }

    @Test func savesDNSRecordAndReloads() async throws {
        let server = StubServer { request in
            switch (request.method, request.path) {
            case ("POST", "/zones/a/dns_records"):
                return .result(#"{"id":"new","name":"www.a.example","type":"A","content":"192.0.2.1"}"#)
            case (_, "/zones/a/dns_records"):
                return .result(#"[{"id":"new","name":"www.a.example","type":"A","content":"192.0.2.1"}]"#)
            default:
                return .zones
            }
        }
        let shell = ShellRecorder()
        let dns = DNSViewModel(workspace: try await .signedIn(to: server, shell: shell))
        var draft = DNSRecordDraft()
        draft.name = "www"
        draft.content = "192.0.2.1"
        dns.editor = draft
        try await dns.save(draft)
        #expect(dns.editor == nil)
        #expect(dns.records.map(\.id) == ["new"])
        #expect(shell.notices == ["DNS record created."])

        dns.filter.searchText = "nothing"
        #expect(dns.filteredRecords.isEmpty)
        dns.filter.searchText = "WWW"
        #expect(dns.filteredRecords.count == 1)
    }

    /// An empty list after a failure must not read as "this zone has no records".
    @Test func dnsReportsAFailedLoad() async throws {
        let server = StubServer { request in
            request.path == "/zones" ? .zones : .failure(403, message: "No access")
        }
        let shell = ShellRecorder()
        let dns = DNSViewModel(workspace: try await .signedIn(to: server, shell: shell))
        await dns.loadRecords()
        #expect(dns.records.isEmpty)
        #expect(dns.loadFailure == "HTTP 403: [1000] No access")
        #expect(dns.isUnavailable)
        #expect(shell.errors.isEmpty)
    }

    /// The editor must stay open with the user's input when Cloudflare refuses the record.
    @Test func keepsDNSEditorOpenAfterFailure() async throws {
        let server = StubServer { request in
            request.method == "POST" ? .failure(400, message: "Bad record") : request.path == "/zones" ? .zones : .result("[]")
        }
        let shell = ShellRecorder()
        let dns = DNSViewModel(workspace: try await .signedIn(to: server, shell: shell))
        let draft = DNSRecordDraft()
        dns.editor = draft
        await #expect(throws: CloudflareAPIError.httpStatus(400, "[1000] Bad record")) { try await dns.save(draft) }
        #expect(dns.editor == draft)
        #expect(shell.errors.isEmpty)
    }

    @Test func workersShowScriptsWhenOtherPartsFail() async throws {
        let server = StubServer { request in
            switch request.path {
            case "/zones": .zones
            case "/accounts/\(testAccountID)/workers/scripts": .result(#"[{"id":"api"},{"id":"site"}]"#)
            case "/zones/a/workers/routes": .result(#"[{"id":"1","pattern":"a.example/*","script":"api"},{"id":"2","pattern":"b"}]"#)
            case "/zones/b/workers/routes": .failure(401)
            default: .failure(403)
            }
        }
        let workspace = try await Workspace.signedIn(to: server)
        let workers = WorkersViewModel(workspace: workspace)
        var didEndSession = false
        workspace.onUnauthorized = { didEndSession = true; return true }
        await workers.refresh()
        #expect(workers.summaries.map(\.routeCount) == [1, 0])
        #expect(workers.usage == nil)
        #expect(workers.usageStatusMessage != nil)

        workspace.selectZone("b")
        await workers.refresh()
        #expect(workers.summaries.map(\.routeCount) == [nil, nil])
        #expect(server.requests(to: "/accounts/\(testAccountID)/workers/scripts").count == 1)
        #expect(didEndSession == false)
    }

    @Test func mailLoadsWhatItCan() async throws {
        let server = StubServer { request in
            switch request.path {
            case "/zones": .zones
            case "/zones/a/email/routing": .result(#"{"enabled":true,"status":"ready"}"#)
            case "/zones/a/email/routing/rules": .result(#"[{"id":"1","name":"Second","priority":2,"actions":[],"matchers":[]},{"id":"2","name":"First","priority":1,"actions":[{"type":"forward","value":["me@a.example"]}],"matchers":[{"type":"literal","field":"to","value":"x@a.example"}]}]"#)
            case "/zones/a/email/routing/rules/catch_all": .failure(404)
            case "/zones/a/email/routing/dns": .failure(403, message: "No DNS")
            default: .result(#"[{"id":"1","email":"b@x.y"},{"id":"2","email":"c@x.y","verified":"2024-01-01T00:00:00Z"}]"#)
            }
        }
        let mail = MailViewModel(workspace: try await .signedIn(to: server))
        await mail.loadRouting()
        #expect(mail.routingSettings?.enabled == true)
        #expect(mail.routingRules.map(\.title) == ["First", "Second"])
        #expect(mail.routingRules.first?.actionSummary == "me@a.example")
        #expect(mail.catchAll == nil)
        #expect(mail.destinationAddresses.map(\.email) == ["c@x.y", "b@x.y"])
        #expect(mail.routingStatusMessage == "DNS: HTTP 403: [1000] No DNS")
        #expect(mail.canEnableRouting == false)
    }

    @Test func rulesRememberFailuresPerPhase() async throws {
        let server = StubServer { request in
            if request.path == "/zones" { return .zones }
            if request.path.contains("http_ratelimit") { return .failure(404) }
            if request.path.contains("http_request_origin") { return .failure(403) }
            return .result(#"{"id":"rs","name":"default","rules":[{"id":"r","action":"block","enabled":true}]}"#)
        }
        let rules = RulesViewModel(workspace: try await .signedIn(to: server))
        #expect(rules.state(for: .rateLimit) == .notLoaded)
        await rules.loadPhase(.rateLimit)
        await rules.loadPhase(.origin)
        await rules.loadPhase(.firewallCustom)
        #expect(rules.state(for: .rateLimit) == .loaded(nil))
        #expect(rules.state(for: .origin).errorMessage != nil)
        #expect(rules.state(for: .firewallCustom).ruleset?.rules.count == 1)
        #expect(rules.loadedPhaseCount == 3)
    }

    @Test func screenLoaderKeepsOnlyTheLatestResult() async {
        let loader = ScreenLoader<Int>()
        let gate = Gate()
        async let slow: Void = loader.load {
            await gate.pass()
            return 1
        }
        await gate.waitForArrival()
        await loader.load { 2 }
        await gate.open()
        await slow
        #expect(loader.value == 2)
        #expect(loader.isLoading == false)

        await loader.load { throw URLError(.cancelled) }
        #expect(loader.errorMessage == nil)
        await loader.load { throw CloudflareAPIError.rateLimited }
        #expect(loader.errorMessage != nil)
        #expect(loader.value == 2)
    }
}
