import SwiftUI

struct AuthenticationView: View {
    @Environment(AuthenticationViewModel.self) private var authentication

    private let websiteURL = URL(string: "https://cfpanel.zhaohe.org")!
    private let githubURL = URL(string: "https://github.com/resistanceto/CFPanel")!

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 22) {
                    AuthenticationHeroCard(isOAuthConfigured: OAuthConfig.isConfigured)

                    VStack(spacing: 14) {
                        NavigationLink {
                            OAuthPermissionsView()
                        } label: {
                            AuthActionButtonLabel(
                                title: authentication.isAuthorizingWithOAuth ? "Authorizing..." : "Continue with Cloudflare",
                                subtitle: "Pick the scope set first, then continue in the browser",
                                icon: "lock.shield.fill",
                                emphasized: true
                            )
                        }
                        .disabled(OAuthConfig.isConfigured == false)

                        NavigationLink {
                            AccountTokenSignInView()
                        } label: {
                            AuthActionButtonLabel(
                                title: "Use Account Token",
                                subtitle: "Paste a token and account ID for direct access",
                                icon: "key.horizontal.fill",
                                emphasized: false
                            )
                        }
                    }

                    AuthenticationLinksCard(
                        websiteURL: websiteURL,
                        githubURL: githubURL
                    )
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 24)
            }
            .background(AuthenticationBackground())
            .toolbar(.hidden, for: .navigationBar)
        }
    }
}

private struct AuthenticationHeroCard: View {
    let isOAuthConfigured: Bool

    var body: some View {
        AuthenticationCard {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("CFPanel")
                            .font(.system(size: 34, weight: .bold, design: .rounded))

                        Text("A focused Cloudflare control room for iPhone and iPad.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    ZStack {
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .fill(.orange.opacity(0.14))
                            .frame(width: 68, height: 68)
                        Image(systemName: "cloud.fill")
                            .font(.system(size: 28, weight: .semibold))
                            .foregroundStyle(.orange)
                    }
                }

                HStack(spacing: 12) {
                    AuthenticationPill(
                        title: isOAuthConfigured ? "OAuth Ready" : "OAuth Missing",
                        tint: isOAuthConfigured ? .green : .orange,
                        systemImage: isOAuthConfigured ? "checkmark.seal.fill" : "exclamationmark.triangle.fill"
                    )

                    AuthenticationPill(
                        title: "Private by Design",
                        tint: .blue,
                        systemImage: "lock.fill"
                    )
                }

                Text("Choose browser-based OAuth when you want flexible scopes, or use an account token when you need a direct manual setup.")
                    .footnoteStyle()
            }
        }
    }
}

private struct AuthenticationPill: View {
    let title: String
    let tint: Color
    let systemImage: String

    var body: some View {
        Label(title, systemImage: systemImage)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(tint.opacity(0.12), in: Capsule())
    }
}

private struct AuthActionButtonLabel: View {
    let title: String
    let subtitle: String
    let icon: String
    let emphasized: Bool

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill((emphasized ? Color.white.opacity(0.20) : Color.accentColor.opacity(0.12)))
                    .frame(width: 48, height: 48)

                Image(systemName: icon)
                    .font(.title3.weight(.semibold))
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                Text(subtitle)
                    .font(.footnote)
                    .foregroundStyle(emphasized ? .white.opacity(0.86) : .secondary)
                    .multilineTextAlignment(.leading)
            }

            Spacer()

            Image(systemName: "arrow.right.circle.fill")
                .font(.title3)
                .opacity(0.9)
        }
        .foregroundStyle(emphasized ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 18)
        .padding(.vertical, 18)
        .background(
            Group {
                if emphasized {
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color.orange,
                                    Color(red: 0.96, green: 0.47, blue: 0.15)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                } else {
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .fill(.ultraThinMaterial)
                }
            }
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(emphasized ? Color.clear : Color.primary.opacity(0.08), lineWidth: 1)
        )
        .shadow(color: emphasized ? .orange.opacity(0.20) : .black.opacity(0.04), radius: 14, x: 0, y: 8)
    }
}

private struct AuthenticationLinksCard: View {
    let websiteURL: URL
    let githubURL: URL

    var body: some View {
        AuthenticationCard {
            VStack(alignment: .leading, spacing: 14) {
                Text("Project Links")
                    .font(.headline)

                Link(destination: websiteURL) {
                    AuthenticationLinkRow(
                        imageName: "cfpanel_logo",
                        title: "Official Website",
                        detail: "cfpanel.zhaohe.org"
                    )
                }
                .buttonStyle(.plain)

                Divider()
                    .padding(.leading, 50)

                Link(destination: githubURL) {
                    AuthenticationLinkRow(
                        imageName: "github_logo",
                        title: "GitHub",
                        detail: "Open the source repository"
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }
}

private struct AuthenticationLinkRow: View {
    let imageName: String
    let title: String
    let detail: String

    var body: some View {
        HStack(spacing: 12) {
            Image(imageName)
                .resizable()
                .scaledToFit()
                .padding(8)
                .frame(width: 38, height: 38)
                .background(Color.white.opacity(0.72), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(detail)
                    .footnoteStyle()
            }

            Spacer()

            Image(systemName: "arrow.up.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 10)
    }
}
