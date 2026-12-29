import SwiftUI

struct OAuthPermissionsView: View {
    @Environment(AuthenticationViewModel.self) private var authentication
    @AppStorage("pinned_zone_id") private var pinnedZoneID = ""

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 18) {
                OAuthPermissionHeroCard(
                    selectedScopeCount: authentication.oauthPermissions.scopes.count,
                    selectedPreset: authentication.oauthPermissions.preset
                )

                AuthenticationCard {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Quick Access")
                            .font(.title3.bold())
                            .foregroundStyle(.primary)

                        VStack(spacing: 10) {
                            presetCard(.readOnly, systemImage: "eye.fill", accent: .blue)
                            presetCard(.readWrite, systemImage: "square.and.pencil", accent: .orange)
                        }

                        Text("Need something custom? Fine-tune the module switches below.")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.primary.opacity(0.72))
                    }
                }

                AuthenticationCard {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Scope Modules")
                            .font(.title3.bold())
                            .foregroundStyle(.primary)

                        Text("Need something custom? Adjust individual modules here.")
                            .footnoteStyle()

                        VStack(spacing: 12) {
                            ForEach(authentication.oauthPermissions.permissions) { permission in
                                OAuthPermissionRow(
                                    permission: permission,
                                    onToggle: { authentication.oauthPermissions.toggleRead(permission.id) },
                                    onToggleEdit: { authentication.oauthPermissions.toggleEdit(permission.id) }
                                )
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, 96)
        }
        .background(AuthenticationBackground())
        .navigationTitle("OAuth Access")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            Button {
                Task { await authentication.signInWithOAuth(preferredZoneID: pinnedZoneID) }
            } label: {
                HStack(spacing: 10) {
                    if authentication.isAuthorizingWithOAuth {
                        ProgressView()
                            .tint(.white)
                    }

                    Text(authentication.isAuthorizingWithOAuth ? "Authorizing..." : "Sign in with Cloudflare Account")
                        .font(.headline)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(PrimaryActionButtonStyle())
            .disabled(authentication.isAuthorizingWithOAuth || OAuthConfig.isConfigured == false)
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
        }
    }

    private func presetCard(_ preset: OAuthPermissionPreset, systemImage: String, accent: Color) -> some View {
        OAuthPresetCard(
            title: preset.title,
            systemImage: systemImage,
            accent: accent,
            isSelected: authentication.oauthPermissions.preset == preset
        ) {
            authentication.oauthPermissions.apply(preset)
        }
    }
}

private struct OAuthPermissionHeroCard: View {
    let selectedScopeCount: Int
    let selectedPreset: OAuthPermissionPreset?

    private var presetTitle: String {
        selectedPreset?.title ?? "Custom Selection"
    }

    var body: some View {
        AuthenticationCard {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Review OAuth Access")
                            .font(.title3.bold())

                        Text("Pick the scope set here first. The choices on this screen are the exact scopes CFPanel will send to Cloudflare.")
                            .footnoteStyle()
                    }

                    Spacer()

                    Image(systemName: "slider.horizontal.3")
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(.orange)
                        .padding(12)
                        .background(.orange.opacity(0.14), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }

                HStack(spacing: 12) {
                    AuthenticationMetricTile(
                        value: selectedScopeCount.formatted(),
                        label: "Selected Scopes",
                        tint: .orange
                    )

                    AuthenticationMetricTile(
                        value: presetTitle,
                        label: "Preset",
                        tint: .blue
                    )
                }
            }
        }
    }
}

private struct AuthenticationMetricTile: View {
    let value: String
    let label: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(.headline)
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint.opacity(0.10), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

private struct OAuthPresetCard: View {
    let title: String
    let systemImage: String
    let accent: Color
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: systemImage)
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(accent)
                    .frame(width: 40, height: 40)
                    .background(isSelected ? accent.opacity(0.18) : accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                VStack(alignment: .leading, spacing: 6) {
                    Text(title)
                        .font(.headline.weight(.semibold))
                        .foregroundStyle(isSelected ? accent : .primary)

                    Text(isSelected ? "Currently used for the Cloudflare browser sign-in." : "Tap to switch this authorization mode.")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(isSelected ? Color.primary.opacity(0.82) : Color.secondary)
                        .multilineTextAlignment(.leading)
                }

                Spacer()

                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(isSelected ? accent : Color.secondary.opacity(0.45))
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(isSelected ? accent.opacity(0.12) : Color(.secondarySystemBackground))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(isSelected ? accent.opacity(0.72) : Color(.separator), lineWidth: isSelected ? 1.6 : 1)
            )
            .shadow(color: isSelected ? accent.opacity(0.16) : .clear, radius: 12, x: 0, y: 8)
        }
        .buttonStyle(.plain)
    }
}

private struct OAuthPermissionRow: View {
    let permission: OAuthFeaturePermission
    let onToggle: () -> Void
    let onToggleEdit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 6) {
                        Text(permission.title)
                            .font(.subheadline.weight(.semibold))

                        if permission.isRequired {
                            Text("Required")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.orange)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(.orange.opacity(0.14), in: Capsule())
                        }
                    }

                    Text(permission.description)
                        .footnoteStyle()
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 10) {
                    OAuthPermissionToggleControl(
                        title: "Read",
                        isOn: permission.isEnabled,
                        isDisabled: permission.isRequired,
                        action: onToggle
                    )

                    if permission.hasEditOption {
                        OAuthPermissionToggleControl(
                            title: "Write",
                            isOn: permission.canEdit,
                            isDisabled: permission.isEnabled == false,
                            action: onToggleEdit
                        )
                    }
                }
            }
        }
        .padding(14)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
        )
        .opacity(permission.isEnabled ? 1 : 0.6)
    }
}

private struct OAuthPermissionToggleControl: View {
    let title: String
    let isOn: Bool
    let isDisabled: Bool
    let action: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            Toggle("", isOn: Binding(
                get: { isOn },
                set: { _ in action() }
            ))
            .labelsHidden()
            .disabled(isDisabled)
        }
    }
}
