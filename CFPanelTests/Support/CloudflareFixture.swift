import Foundation
@testable import CFPanel

/// A small Cloudflare account. The JSON follows the examples in Cloudflare's API reference.
enum CloudflareFixture {
    static let srvRecord: DNSRecord = load(srvRecordJSON)
    static let project: PagesProject = load(projectJSON)
    static let deployment: PagesDeployment = load(deploymentJSON)
    static let namespace: KVNamespace = load(#"{"id":"n","title":"sessions","supports_url_encoding":true}"#)
    static let queue: CloudflareQueue = load(queueJSON)
    static let hyperdrive: HyperdriveConfig = load(hyperdriveJSON)

    private static func load<Value: Decodable>(_ json: String) -> Value {
        do {
            return try decode(json)
        } catch {
            fatalError("Invalid fixture for \(Value.self): \(error)")
        }
    }

    nonisolated private static let date = "2026-12-20T10:15:30.123456Z"
    nonisolated private static let srvRecordJSON = """
    {"id":"r3","name":"_sip._tcp.a.example","type":"SRV","content":"10 5 5060 sip.a.example","ttl":600,
     "data":{"priority":10,"weight":5,"port":5060,"target":"sip.a.example"},"modified_on":"\(date)"}
    """
    nonisolated private static let deploymentJSON = """
    {"id":"d1","short_id":"d1","url":"https://d1.shop.pages.dev","environment":"production","created_on":"\(date)",
     "modified_on":"\(date)","latest_stage":{"name":"deploy","status":"success"}}
    """
    nonisolated private static let projectJSON = """
    {"id":"p1","name":"shop","subdomain":"shop.pages.dev","production_branch":"main","canonical_deployment":\(deploymentJSON)}
    """
    nonisolated private static let queueJSON = """
    {"queue_id":"q","queue_name":"jobs","created_on":"\(date)","settings":{"delivery_delay":5,"message_retention_period":345600},
     "producers":[{"type":"worker","script":"api"}],
     "consumers":[{"type":"worker","script_name":"jobs","settings":{"batch_size":10,"max_retries":3,"max_wait_time_ms":5000}}]}
    """
    nonisolated private static let hyperdriveJSON = """
    {"id":"h","name":"orders-db","origin":{"host":"db.a.example","port":5432,"database":"orders","user":"app","scheme":"postgres"},
     "caching":{"max_age":60},"created_on":"\(date)"}
    """

    @Sendable
    nonisolated static func respond(to request: StubRequest) -> StubResponse {
        let path = request.path
            .replacingOccurrences(of: "/accounts/\(testAccountID)", with: "/account")
            .replacingOccurrences(of: "/zones/a/", with: "/zone/")

        switch path {
        case "/zones": return .zones
        case "/account/tokens/verify": return .result(#"{"id":"f0f0f0f0f0f0f0f0f0f0f0f0f0f0f0f0","status":"active"}"#)
        case "/graphql": return graphQL(request)
        case "/zones/a":
            return .result(#"{"id":"a","name":"a.example","status":"active","type":"full","paused":false,"name_servers":["ada.ns.cloudflare.com","bob.ns.cloudflare.com"],"original_registrar":"Example Registrar","account":{"id":"1","name":"Acme"}}"#)
        case "/zone/dns_settings":
            return .result(#"{"flatten_all_cnames":false,"multi_provider":false,"ns_ttl":86400,"zone_mode":"standard"}"#)
        case "/zone/dns_records":
            return .result("""
            [{"id":"r1","name":"a.example","type":"A","content":"192.0.2.1","ttl":1,"proxied":true},
             {"id":"r2","name":"*.a.example","type":"CNAME","content":"a.example","ttl":300,"proxied":false,"comment":"Preview hosts"},
             \(srvRecordJSON)]
            """)
        case "/zone/settings/ssl": return .result(#"{"value":"strict"}"#)
        case "/zone/settings/min_tls_version": return .result(#"{"value":"1.2"}"#)
        case "/zone/settings/cache_level": return .result(#"{"value":"aggressive"}"#)
        case "/zone/settings/browser_cache_ttl": return .result(#"{"value":14400}"#)
        case "/zone/settings/security_level": return .result(#"{"value":"medium"}"#)
        case "/zone/settings/security_header":
            return .result(#"{"value":{"strict_transport_security":{"enabled":true,"max_age":31536000,"include_subdomains":true}}}"#)
        case _ where path.hasPrefix("/zone/settings/"): return .result(#"{"value":"on"}"#)
        case "/zone/email/routing": return .result(#"{"enabled":false,"status":"unconfigured"}"#)
        case "/zone/email/routing/dns":
            return .result(#"[{"type":"MX","name":"a.example","content":"route1.mx.cloudflare.net","priority":12,"ttl":1}]"#)
        case "/zone/email/routing/rules", "/zone/email/routing/rules/catch_all":
            let rule = #"{"id":"1","name":"Support","enabled":true,"priority":0,"actions":[{"type":"forward","value":["me@example.net"]}],"matchers":[{"type":"literal","field":"to","value":"support@a.example"}]}"#
            return .result(path.hasSuffix("rules") ? "[\(rule)]" : rule)
        case "/account/email/routing/addresses":
            return .result(#"[{"id":"1","email":"me@example.net","verified":"\#(date)"},{"id":"2","email":"you@example.net"}]"#)
        case "/zone/email/sending/subdomains": return .result(#"[{"tag":"s1","name":"mail.a.example","enabled":true}]"#)
        case "/zone/rulesets/phases/http_request_firewall_custom/entrypoint":
            return .result("""
            {"id":"rs","name":"default","kind":"zone","version":"4","rules":[
              {"id":"1","action":"block","description":"Block bad bots","expression":"(cf.client.bot)","enabled":true},
              {"id":"2","action":"execute","action_parameters":{"id":"efb7b8c949ac4650a09736fc376e9aee"},"expression":"true","enabled":false}]}
            """)
        case "/account/logs/audit":
            return .result("""
            [{"id":"1","action":{"type":"update","result":"success","time":"\(date)"},"actor":{"email":"me@example.net","context":"dash"},
              "resource":{"id":"r1","type":"dns_records","product":"dns"},"zone":{"id":"a","name":"a.example"}}]
            """)
        case "/account/pages/projects": return .result("[\(projectJSON)]")
        case "/account/pages/projects/shop/deployments": return .result("[\(deploymentJSON)]")
        case "/account/pages/projects/shop/deployments/d1/history/logs":
            return .result(#"{"data":[{"line":"Cloning repository...","ts":"\#(date)"},{"line":"Success: Finished cloning repository files","ts":"\#(date)"}],"total":2}"#)
        case "/account/pages/projects/shop/domains":
            return .result(#"[{"id":"1","name":"shop.a.example","status":"active"},{"id":"2","name":"new.a.example","status":"pending","validation_data":{"method":"txt","status":"pending","txt_name":"_cf","txt_value":"abc"}}]"#)
        case "/account/workers/scripts":
            return .result(#"[{"id":"api","modified_on":"\#(date)","usage_model":"standard","has_modules":true}]"#)
        case "/zone/workers/routes": return .result(#"[{"id":"1","pattern":"a.example/api/*","script":"api"}]"#)
        case "/account/workers/subdomain": return .result(#"{"subdomain":"acme"}"#)
        case "/account/workers/scripts/api/subdomain": return .result(#"{"enabled":true,"previews_enabled":false}"#)
        case "/account/workers/domains":
            return .result(#"[{"id":"1","hostname":"api.a.example","service":"api","zone_name":"a.example"}]"#)
        case "/account/workers/scripts/api/deployments":
            return .result(#"{"deployments":[{"id":"8f1d0c3e-0000-4000-8000-000000000000","source":"wrangler","strategy":"percentage","created_on":"\#(date)","author_email":"me@example.net","versions":[{"version_id":"v2","percentage":90},{"version_id":"v1","percentage":10}]}]}"#)
        case "/account/workers/scripts/api/versions":
            return .result(#"{"items":[{"id":"v1","number":1,"metadata":{"source":"wrangler"}},{"id":"v2","number":2,"metadata":{"source":"wrangler"}}]}"#)
        case "/account/workers/scripts/api/settings":
            return .result(#"{"compatibility_date":"2026-12-01","usage_model":"standard","bindings":[{"type":"kv_namespace","name":"SESSIONS","namespace_id":"n"}],"observability":{"enabled":true}}"#)
        case "/account/workers/scripts/api/schedules": return .result(#"{"schedules":[{"cron":"*/5 * * * *"}]}"#)
        case "/account/storage/kv/namespaces/n/keys":
            return .result(#"[{"name":"user:1","expiration":1798761600},{"name":"user:2","metadata":{"role":"admin"}}]"#, info: #"{"cursor":"next"}"#)
        case "/account/queues/q": return .result(queueJSON)
        case "/account/hyperdrive/configs/h": return .result(hyperdriveJSON)
        default: return .failure(404, message: "No fixture for \(path)")
        }
    }

    nonisolated private static func graphQL(_ request: StubRequest) -> StubResponse {
        if request.json?["query"]?.stringValue?.contains("WorkersUsage") == true {
            return .json(#"{"data":{"viewer":{"accounts":[{"month":[{"sum":{"requests":1234567,"errors":321,"subrequests":98765,"cpuTimeUs":5400000},"quantiles":{"cpuTimeP50":1200}}],"today":[{"sum":{"requests":45678,"cpuTimeUs":2300000}}]}]}}}"#)
        }
        let points = (0 ..< 24).map { hour in
            let requests = 1_000 + (hour * 737) % 900
            return #"{"sum":{"requests":\#(requests),"bytes":\#(requests * 20_000)},"dimensions":{"timeslot":"2026-12-20T\#(hour < 10 ? "0" : "")\#(hour):00:00Z"}}"#
        }
        return .json("""
        {"data":{"viewer":{"zones":[{"totals":[{"uniq":{"uniques":4321},"sum":{"requests":35000,"bytes":700000000,
          "cachedRequests":21000,"cachedBytes":450000000,"threats":12,"pageViews":9000,
          "responseStatusMap":[{"edgeResponseStatus":200,"requests":32000},{"edgeResponseStatus":301,"requests":1500},
                               {"edgeResponseStatus":404,"requests":1200},{"edgeResponseStatus":503,"requests":300}],
          "countryMap":[{"clientCountryName":"US","requests":20000},{"clientCountryName":"DE","requests":9000},{"clientCountryName":"JP","requests":6000}],
          "contentTypeMap":[{"edgeResponseContentTypeName":"html","requests":15000},{"edgeResponseContentTypeName":"js","requests":12000}]}}],
          "series":[\(points.joined(separator: ","))]}]}}}
        """)
    }
}
