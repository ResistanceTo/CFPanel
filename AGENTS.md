# AGENTS.md

## Project Identity

`CFPanel` is a native SwiftUI iOS client for managing Cloudflare from iPhone and iPad.

The product is positioned as:

- A fast mobile operations console for Cloudflare users, developers, and operators.
- A direct client-to-Cloudflare app with no relay backend.
- A tool for incident response, DNS changes, Workers and Pages inspection, cache/security actions, and account-level platform visibility.

Important trust model:

- This app handles high-value Cloudflare credentials and infrastructure surfaces.
- Any change affecting authentication, storage, telemetry, or network transport should be treated as security-sensitive.
- The app connects directly to Cloudflare public APIs from the device.

## Product Principles

- Mobile-first, operational, low-friction UI.
- Prefer fast paths for common actions; keep advanced controls secondary.
- Keep the app client-side only.
- Minimize unnecessary stored data.
- Use scoped credentials and show only the permissions actually needed.

## Repository Shape

- `CFPanel/`: app source. The structure is described in `CFPanel/App/Architecture.md`.
- `CFPanelTests/`: unit tests (Swift Testing). `StubServer` answers in place of Cloudflare.
- `CFPanel.xcodeproj/`: Xcode project. Folders are synchronized, so new files need no project change.
- `dev.md`: product vision, privacy model, App Store positioning.
- `docs/upgrade-plan.md`: plan for version 2.0.

## Architecture Summary

SwiftUI and Observation. `AppContainer` is the composition root.

- `Workspace` owns the session and the selected zone. All zone and account requests go through it, so that
  responses never show up under the wrong site.
- Each product area has one view model, which owns its state. There are no global stores.
- `AppModel` is the app shell: selected tab and global alert. Features reach it through `AppShellActions`.

Do not:

- Turn `AppModel` or `Workspace` into a catch-all. Feature state belongs to the feature's view model.
- Call `CloudflareAPI` from views.
- Add properties to a view model that only forward to another object.

## Authentication Model

There are two main auth paths:

- OAuth
- Account/API token

Authentication code lives primarily in:

- `AuthenticationView.swift` and `AuthenticationViewModel.swift`
- `CredentialStore.swift`: the saved session
- `OAuthClient.swift`, `OAuthAuthorizer.swift`, `OAuthTokenManager.swift`: the OAuth flow and its tokens
- `OAuthScopeCatalog.swift`: the scopes CFPanel asks for

All of them are in `CFPanel/Features/Authentication/`.

Rules for auth-related changes:

- Treat all credential handling as security-sensitive.
- Tokens belong in Keychain, not plain preferences.
- Never log tokens, authorization codes, or identities.
- Credentials saved by released versions must stay readable. `CredentialStoreTests` covers their formats.
- Do not guess Cloudflare OAuth scope IDs.
- When adjusting OAuth scopes, verify against Cloudflare `/oauth/scopes` output or official docs.
- Prefer exposing only the scopes CFPanel actually uses.

If the repository contains a local OAuth scope dump such as `response.json`, use it as a reference artifact for current scope IDs before editing scope catalogs.

## Cloudflare API Layer

The shared API surface is `CloudflareAPI` in `Core/Networking/`.

Pattern:

- Endpoint groups are extensions in `Core/Networking/Endpoints/`.
- `Endpoint` builds and encodes URLs. Pass raw names, and never encode a path by hand.
- Use `fetchAll` only for lists that document pagination in the API reference, and `fetchList` for the others.

When editing networking code:

- Preserve direct device-to-Cloudflare behavior.
- Keep authorization handling centralized.
- Avoid duplicating transport logic in feature code.
- Redact sensitive identifiers in diagnostics/logging.
- Be careful with unauthorized-session handling and retry behavior.

## Data and Privacy Rules

The intended storage model is:

- Secrets: Keychain.
- Non-secret preferences: `@AppStorage`, on this device only.
- Cloudflare operational data: memory only unless there is a very strong reason otherwise.

Do not:

- Add hidden telemetry.
- Send credentials to non-Cloudflare endpoints.
- Persist infrastructure inventory casually.
- Store secrets in `UserDefaults` or arbitrary files.

## UI and UX Guidance

This project is not a generic dashboard skin. It is an operational tool.

Prefer:

- Short paths for primary actions.
- Progressive disclosure for advanced settings.
- Clear distinction between common flows and expert-only flows.
- High-signal cards and controls over explanatory clutter.

Avoid:

- Repeating the same meaning with multiple controls.
- Large informational blocks that users will skip in primary flows.
- Mobile-hostile dense desktop-style settings walls.

Recent UI direction around auth:

- OAuth quick presets are the primary path.
- Fine-grained scope editing is secondary.
- CTA placement should favor visibility without adding noise.
- Token login should feel like a compact form, not a docs page.

## Code Style

- SwiftUI-first. Avoid UIKit unless truly necessary.
- Prefer modern SwiftUI APIs.
- Use `NavigationStack`.
- Prefer `foregroundStyle`, modern `alert`, modern `onChange`, etc.
- Prefer `LocalizedStringResource` for user-facing enum titles and copy surfaces where appropriate.
- Keep types focused and grouped by feature/domain.
- Split large API surfaces into extension files by product area.

## Build and Tooling Notes

- Main Xcode project: `CFPanel.xcodeproj`
- Schemes and targets: `CFPanel` (app) and `CFPanelTests` (run with the `CFPanel` scheme)
- Stack: Swift 6 language mode, main-actor isolation by default, SwiftUI, Observation. No dependencies.

```bash
xcodebuild -project CFPanel.xcodeproj -scheme CFPanel -destination 'platform=iOS Simulator,name=iPhone 17 Pro' test
```

When using shell commands in this repository, local project convention prefers prefixing commands with `rtk`.

Examples:

- `rtk rg --files`
- `rtk sed -n '1,200p' <file>`
- `rtk git diff`

## High-Value Files To Read First

When onboarding into the codebase, start with:

1. `dev.md`
2. `CFPanel/App/Architecture.md`
3. `CFPanel/App/Workspace/Workspace.swift`
4. `CFPanel/Core/Networking/CloudflareAPI.swift`
5. `CFPanel/Features/Authentication/AuthenticationViewModel.swift`

## Safe Change Strategy

For most changes:

1. Identify the feature folder first.
2. Confirm that the state lives in the feature's view model.
3. Check whether the behavior is zone-scoped, account-scoped, or shell-scoped.
4. If touching OAuth or permissions, verify real Cloudflare scope IDs before editing.
5. Prefer small, local changes over broad architectural rewrites.
6. Run the tests. Add one for every bug you fix.

## Special Warnings

- Cloudflare permission names and OAuth scope IDs do not always match API token naming intuition.
- Some Cloudflare product permissions are split more finely than expected.
- UI changes in auth flows can easily make primary actions harder to find on mobile.
- This app is security-trust-sensitive; “technically works” is not enough for auth or transport changes.

## Definition Of A Good Change Here

A good change in CFPanel usually:

- Improves speed or clarity for mobile operations.
- Preserves the direct-to-Cloudflare trust model.
- Keeps auth and credential handling conservative.
- Fits the existing feature boundaries.
- Avoids unnecessary UI noise.
