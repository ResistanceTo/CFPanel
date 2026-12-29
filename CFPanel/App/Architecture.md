# CFPanel architecture

CFPanel is a SwiftUI app built on Observation. It talks to Cloudflare directly from the device and has no
third-party dependencies.

```
View  ──reads──▶  Feature view model  ──asks──▶  Workspace  ──calls──▶  CloudflareAPI  ──▶  Cloudflare
                         ▲                          │
                         └── resets on zone switch ─┘
```

## Directories

| Path | Contents |
| --- | --- |
| `App/` | Entry point, `AppContainer` (composition root), `AppModel` (selected tab and global alert), `RootView` |
| `App/Workspace/` | Session, zone selection, and the shared loading building blocks |
| `Core/Networking/` | `CloudflareAPI` and what it is made of. Endpoint groups are in `Endpoints/` |
| `Core/Storage/` | `SecureItem` and its Keychain implementation |
| `Domain/Models/` | Cloudflare resources as value types, with the text derived from them |
| `Features/` | One folder per product area: its view model and its views |
| `Features/Common/` | Shared UI: cards, badges, confirmation dialog, device authentication |
| `CFPanelTests/` | Unit tests. `StubServer` answers in place of Cloudflare |

## Workspace

`Workspace` knows the signed-in account, the zones, and the selected zone. Two rules live there, so that no
feature has to remember them:

- **A response belongs to the zone and session it was requested for.** `loadZoneResource` drops it when the
  user has switched sites or signed out in the meantime. It does not mark the resource as loaded either.
- **A change always reaches Cloudflare, but only updates the screen of the zone it was made for.** See
  `changeZone`.

`perform` runs a user action and shows its failure in an alert. `performLoad` runs an automatic load without
one, so opening a screen the token cannot read does not interrupt. The screen must show the failure itself,
from `ResourceLoader.failures`: missing data must never read as "none", "off", or zero.

After a 401, `AuthenticationViewModel` asks Cloudflare whether the token itself is still valid, and only then
ends the session. Some products answer 401 when just their permission is missing.

Features that keep Cloudflare data conform to `WorkspaceScoped` and register themselves. The workspace then
tells them when to drop zone or account data.

## Loading building blocks

- `ResourceLoader` remembers what a feature has loaded and why a load failed, shares requests that are in
  flight, and says whether the feature is busy.
- `AccountCatalog` is an account-level list with its loading and failure state (Pages, KV, R2, and so on).
- `ScreenLoader` and `ScreenAction` are `@State` for screens that load one value or run one change for
  themselves.

## Feature view models

| Type | Responsibility |
| --- | --- |
| `AuthenticationViewModel` | Restore, sign in with token or OAuth, sign out |
| `DashboardViewModel` | Traffic per time range, audit log |
| `DNSViewModel` | Records, filters, editor, discovery, zone file |
| `ZoneSettingsViewModel` | Overview, DNS settings, SSL/TLS, caching, on/off settings |
| `SecurityViewModel` | Under Attack Mode, cache purge |
| `RulesViewModel` | Ruleset phases and rule changes |
| `MailViewModel` | Email Routing and Email Sending |
| `PagesViewModel`, `WorkersViewModel` | Projects and scripts with their detail screens |
| `DataServicesViewModel` | KV, R2, D1, Queues, Vectorize, Hyperdrive |

`AppContainer` creates them and puts them into the environment. View models get the `Workspace`, never
`AppModel`. Alerts reach the app shell through `AppShellActions`.

## Networking

- `Endpoint` builds URLs from raw path segments and encodes each one exactly once. Never encode or join
  paths by hand.
- `CloudflareAPI` sends requests: `fetch` for reads, `send` and `execute` for changes, `fetchList` and
  `fetchAll` for lists. Use `fetchAll` only for endpoints that document pagination. Others ignore `page` and
  repeat their items.
- `RetryPolicy` retries reads only. A change is never sent twice.
- A session ID ties requests to one sign-in. A token refresh that finishes after sign-out is discarded.
- `ZoneSetting` ties the ID of a zone setting to the type of its value. On/off settings are cases of
  `ZoneToggle`.
- Models read fields that Cloudflare may extend with `decodeKnown` or as optionals, so that a new value does
  not make a whole resource unreadable.

## Authentication

- `CredentialStore` saves the session, and moves credentials written by early versions.
- `OAuthTokenManager` owns the OAuth tokens. It runs one refresh at a time, because Cloudflare replaces the
  refresh token on every use.
- `OAuthClient` talks to the OAuth endpoints. `OAuthAuthorizer` shows the sign-in page.
- `OAuthScopeCatalog` lists the scopes. They must match the registered OAuth client.

Tokens, codes, and identities are never logged. Request logs go through `RequestRedactor`.

## Adding a feature

1. Add the models, and the endpoints as an extension in `Core/Networking/Endpoints/`.
2. Load through `Workspace` in the view model of the product area. Add a view model only for a new area.
3. Require `DangerousActionAuthorizer` and a countdown confirmation for anything destructive.
4. Test decoding with a response from Cloudflare's API reference, and the behavior with `StubServer`.
