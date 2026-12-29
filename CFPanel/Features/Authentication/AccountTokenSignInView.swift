import SwiftUI

struct AccountTokenSignInView: View {
    @Environment(AuthenticationViewModel.self) private var authentication
    @AppStorage("pinned_zone_id") private var pinnedZoneID = ""

    @State private var isShowingTokenHelp = false
    @State private var isShowingToken = false

    /// Account tokens have their own page. Tokens from the profile page belong to a user and cannot sign in here.
    private let tokenManagementURL = URL(string: "https://dash.cloudflare.com/?to=/:account/api-tokens")!
    private let tokenDocsURL = URL(string: "https://developers.cloudflare.com/fundamentals/api/get-started/create-token/")!

    var body: some View {
        @Bindable var authentication = authentication

        ScrollView {
            VStack(spacing: 18) {
                AuthenticationCard {
                    VStack(alignment: .leading, spacing: 14) {
                        Label("Account ID", systemImage: "building.2.crop.circle")
                            .font(.headline)

                        AuthFieldShell {
                            TextField("32-character Account ID", text: $authentication.accountIDInput)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .keyboardType(.asciiCapable)
                                .submitLabel(.done)
                                .font(.system(.body, design: .monospaced))
                        }
                    }
                }

                AuthenticationCard {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            Label("API Token", systemImage: "key.fill")
                                .font(.headline)

                            Spacer()

                            Button {
                                isShowingToken.toggle()
                            } label: {
                                Label(isShowingToken ? "Hide" : "Show", systemImage: isShowingToken ? "eye.slash" : "eye")
                                    .font(.footnote.weight(.semibold))
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(.secondary)
                        }

                        AuthFieldShell {
                            Group {
                                if isShowingToken {
                                    TextField("API token starting with cfat_", text: $authentication.tokenInput)
                                } else {
                                    SecureField("API token starting with cfat_", text: $authentication.tokenInput)
                                }
                            }
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.asciiCapable)
                            .submitLabel(.done)
                            .font(.system(.body, design: .monospaced))
                        }

                        HStack {
                            Button {
                                Task { await authentication.signInWithToken(preferredZoneID: pinnedZoneID) }
                            } label: {
                                HStack(spacing: 10) {
                                    if authentication.isAuthenticating {
                                        ProgressView()
                                            .tint(.white)
                                    }

                                    Text(authentication.isAuthenticating ? "Checking Token..." : "Connect with Account Token")
                                        .font(.headline)
                                        .fontWeight(.semibold)
                                }
                                .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(PrimaryActionButtonStyle())
                            .disabled(authentication.isAuthenticating)

                            Button {
                                isShowingTokenHelp = true
                            } label: {
                                Image(systemName: "questionmark.circle")
                                    .font(.title3.weight(.semibold))
                                    .frame(width: 44, height: 44)
                                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(.secondary)
                        }
                    }
                }

                AuthenticationCard {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Label("How to get a token", systemImage: "checkmark.shield")
                                .font(.headline)

                            Spacer()

                            Button("Open Help") {
                                isShowingTokenHelp = true
                            }
                            .font(.footnote.weight(.semibold))
                        }

                        Text("Create a scoped API token in Cloudflare Dashboard, then paste it here with the matching account ID.")
                            .footnoteStyle()
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, 32)
        }
        .background(AuthenticationBackground())
        .navigationTitle("Account Token")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $isShowingTokenHelp) {
            TokenHelpSheet(
                tokenManagementURL: tokenManagementURL,
                tokenDocsURL: tokenDocsURL
            )
        }
    }
}

private struct AuthFieldShell<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(.horizontal, 14)
            .padding(.vertical, 14)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color(.secondarySystemBackground))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(Color(.separator), lineWidth: 1)
            )
    }
}

private struct TokenHelpSheet: View {
    let tokenManagementURL: URL
    let tokenDocsURL: URL

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("How to get a Cloudflare API token")
                            .font(.title3.bold())
                        Text("Create a scoped API token in Cloudflare Dashboard, then paste it into CFPanel.")
                            .foregroundStyle(.secondary)
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        TokenGuideStep(
                            index: 1,
                            title: "Open the account token screen",
                            detail: "Create the token in Manage Account > API Tokens."
                        )
                        TokenGuideStep(
                            index: 2,
                            title: "Create a token, not a Global API Key",
                            detail: "Use a scoped API token so CFPanel only gets the permissions you intend."
                        )
                        TokenGuideStep(
                            index: 3,
                            title: "Add minimum permissions",
                            detail: "Start with Zone:Read. Add product permissions only for the surfaces you plan to manage, such as DNS, Cache Purge, Zone Settings, Pages, Workers, R2, D1, KV, Queues, Vectorize, or Hyperdrive."
                        )
                        TokenGuideStep(
                            index: 4,
                            title: "Enter the matching account ID",
                            detail: "Paste the 32-character Cloudflare account ID that owns this API token so CFPanel can verify it against /accounts/{account_id}/tokens/verify."
                        )
                        TokenGuideStep(
                            index: 5,
                            title: "Copy it once",
                            detail: "Cloudflare only shows the full token value when it is created."
                        )
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        Link(destination: tokenManagementURL) {
                            Label("Open API Tokens Page", systemImage: "safari")
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                        }
                        .buttonStyle(.borderedProminent)

                        Link(destination: tokenDocsURL) {
                            Label("Open Official Token Guide", systemImage: "book")
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                        }
                        .buttonStyle(.bordered)
                    }
                }
                .padding(24)
            }
            .navigationTitle("Token Help")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

private struct TokenGuideStep: View {
    let index: Int
    let title: LocalizedStringResource
    let detail: LocalizedStringResource

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(index.formatted())
                .font(.subheadline.bold())
                .frame(width: 24, height: 24)
                .background(.blue.opacity(0.12), in: Circle())

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.subheadline.bold())
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
