import SwiftUI

struct SiteDNSSettingsView: View {
    @Environment(Workspace.self) private var workspace
    @Environment(ZoneSettingsViewModel.self) private var settings

    var body: some View {
        Form {
            Section("DNS Configuration") {
                if let dnsSettings = settings.dnsSettings {
                    if let zoneMode = dnsSettings.zoneMode {
                        LabeledContent("Zone Mode", value: String(localized: zoneMode.title))
                    }
                    LabeledContent("Flatten All CNAMEs", value: title(for: dnsSettings.flattenAllCNAMES))
                    LabeledContent("Multi-provider DNS", value: title(for: dnsSettings.multiProvider))
                    if let nsTTL = dnsSettings.nsTTL {
                        LabeledContent("Nameserver TTL", value: nsTTL.formatted())
                    }
                } else if settings.isBusy {
                    ProgressView()
                } else if let failure = settings.dnsSettingsFailure {
                    FailureLabel(message: failure)
                } else {
                    Text("No DNS settings loaded for the selected zone.")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("DNS Settings")
        .task(id: workspace.selectedZoneID) { await settings.loadDNSSettings() }
        .refreshable { await settings.loadDNSSettings(force: true) }
    }

    private func title(for isEnabled: Bool) -> String {
        String(localized: isEnabled ? "Enabled" : "Disabled")
    }
}

struct SiteSSLTLSView: View {
    @Environment(Workspace.self) private var workspace
    @Environment(ZoneSettingsViewModel.self) private var settings

    var body: some View {
        Form {
            Section("Encryption") {
                ZoneSettingPicker(
                    "Encryption Mode",
                    value: settings.sslMode,
                    failure: settings.failure(of: .sslMode),
                    options: CloudflareSSLMode.allCases,
                    optionTitle: { String(localized: $0.title) },
                    update: settings.setSSLMode
                )
                ZoneSettingPicker(
                    "Minimum TLS Version",
                    value: settings.minimumTLSVersion,
                    failure: settings.failure(of: .minimumTLSVersion),
                    options: MinimumTLSVersion.allCases,
                    optionTitle: \.title,
                    update: settings.setMinimumTLSVersion
                )
            }

            ZoneToggleSection("HTTPS", toggles: ZoneToggle.https)

            if let hsts = settings.hsts {
                hstsSection(hsts)
            } else if let failure = settings.failure(of: .hsts) {
                Section("HSTS") {
                    FailureLabel(message: failure)
                }
            }
        }
        .navigationTitle("SSL/TLS")
        .disabled(settings.isBusy)
        .task(id: workspace.selectedZoneID) { await settings.loadTLS() }
        .refreshable { await settings.loadTLS(force: true) }
    }

    private func hstsSection(_ hsts: HSTSSettings) -> some View {
        Section("HSTS") {
            VStack(alignment: .leading, spacing: 8) {
                Toggle("HSTS", isOn: .remote(hsts.enabled) { isOn in
                    await settings.updateHSTS { $0.settingEnabled(isOn) }
                })
                Text("Enable HTTP Strict Transport Security to instruct browsers to only connect via HTTPS.")
                    .footnoteStyle()
            }
            .padding(.vertical, 4)

            if hsts.enabled {
                Picker("Max Age", selection: hstsBinding(hsts, \.maxAge)) {
                    ForEach(HSTSSettings.maxAgeOptions, id: \.seconds) { option in
                        Text(option.title).tag(option.seconds)
                    }
                    if HSTSSettings.maxAgeOptions.contains(where: { $0.seconds == hsts.maxAge }) == false {
                        Text(verbatim: "\(hsts.maxAge)s").tag(hsts.maxAge)
                    }
                }
                Toggle("Include Subdomains", isOn: hstsBinding(hsts, \.includeSubdomains))
                Toggle("Preload", isOn: hstsBinding(hsts, \.preload))
                Toggle("No-Sniff Header", isOn: hstsBinding(hsts, \.nosniff))
            }
        }
    }

    private func hstsBinding<Value: Sendable>(
        _ hsts: HSTSSettings,
        _ keyPath: WritableKeyPath<HSTSSettings, Value> & Sendable
    ) -> Binding<Value> {
        .remote(hsts[keyPath: keyPath]) { newValue in
            await settings.updateHSTS {
                var copy = $0
                copy[keyPath: keyPath] = newValue
                return copy
            }
        }
    }
}

struct SiteCachingView: View {
    @Environment(Workspace.self) private var workspace
    @Environment(ZoneSettingsViewModel.self) private var settings

    var body: some View {
        Form {
            ZoneToggleSection("Caching Controls", toggles: ZoneToggle.caching)

            Section {
                ZoneSettingPicker(
                    "Cache Level",
                    value: settings.cacheLevel,
                    failure: settings.failure(of: .cacheLevel),
                    options: CacheLevel.allCases,
                    optionTitle: \.title,
                    update: settings.setCacheLevel
                )
                if let cacheLevel = settings.cacheLevel {
                    Text(cacheLevel.description)
                        .footnoteStyle()
                }
            }

            Section {
                ZoneSettingPicker(
                    "Browser Cache TTL",
                    value: settings.browserCacheTTL,
                    failure: settings.failure(of: .browserCacheTTL),
                    options: BrowserCacheTTL.options(including: settings.browserCacheTTL ?? 0),
                    optionTitle: BrowserCacheTTL.title(for:),
                    update: settings.setBrowserCacheTTL
                )
            }
        }
        .navigationTitle("Caching")
        .disabled(settings.isBusy)
        .task(id: workspace.selectedZoneID) { await settings.loadCaching() }
        .refreshable { await settings.loadCaching(force: true) }
    }
}

/// Settings that are not part of the primary site menus.
struct ZoneSettingsDirectoryView: View {
    @Environment(Workspace.self) private var workspace

    var body: some View {
        Form {
            Section("Current Site") {
                if let zone = workspace.selectedZone {
                    LabeledContent("Active Site", value: zone.name)
                    LabeledContent("Status", value: String(localized: zone.statusTitle))
                } else {
                    Text("Select an active site before opening deeper settings pages.")
                        .foregroundStyle(.secondary)
                }
            }

            Section("Available Menus") {
                link(
                    "Traffic Controls",
                    detail: "Always Use HTTPS, HTTPS rewrites, Development Mode, and Always Online.",
                    toggles: ZoneToggle.traffic
                )
                link(
                    "Security Controls",
                    detail: "Browser Integrity Check, WAF, and Bot Fight Mode.",
                    toggles: ZoneToggle.security
                )
                link(
                    "Edge Features",
                    detail: "HTTP/3, TLS 1.3, WebSockets, 0-RTT, IP geolocation, and WebP.",
                    toggles: ZoneToggle.edge
                )
            }
            .disabled(workspace.selectedZoneID == nil)
        }
        .navigationTitle("Advanced Settings")
    }

    private func link(
        _ title: LocalizedStringResource,
        detail: LocalizedStringResource,
        toggles: [ZoneToggle]
    ) -> some View {
        NavigationLink {
            ZoneToggleGroupView(title: title, toggles: toggles)
        } label: {
            DetailedMenuRow(title: title, detail: detail)
        }
    }
}

private struct ZoneToggleGroupView: View {
    @Environment(Workspace.self) private var workspace
    @Environment(ZoneSettingsViewModel.self) private var settings
    let title: LocalizedStringResource
    let toggles: [ZoneToggle]

    var body: some View {
        Form {
            ZoneToggleSection(title, toggles: toggles)
        }
        .navigationTitle(Text(title))
        .disabled(settings.isBusy)
        .task(id: workspace.selectedZoneID) { await settings.loadToggles(toggles) }
        .refreshable { await settings.loadToggles(toggles, force: true) }
    }
}
