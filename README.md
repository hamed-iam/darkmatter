# Dark Matter

A fast, lightweight, native Mattermost client — built to replace the Electron desktop app.

Dark Matter connects directly to your existing Mattermost server using its REST API and WebSocket
gateway. There is no backend, proxy, or forked server: point it at any Mattermost 9/10/11 server,
sign in, and chat.

```
┌──────────────────────────────────────────────────────────────────┐
│  DarkMatterApp  (macOS · SwiftUI + AppKit)                       │
│  Sidebar · timeline · threads · search · quick switcher ·         │
│  settings · UNUserNotificationCenter bridge                      │
├──────────────────────────────────────────────────────────────────┤
│  DarkMatterCore  (platform-neutral Swift package, 0 dependencies) │
│  MattermostClient · MattermostRealtimeClient · ChatStore ·        │
│  NotificationPolicy · ChatCache · SessionStore · models/parsers   │
├──────────────────────────────────────────────────────────────────┤
│  dmctl  (headless CLI for scripting and live end-to-end tests)    │
└──────────────────────────────────────────────────────────────────┘
```

## Highlights

- **Native macOS app** — SwiftUI interface with AppKit lifecycle integration, dark/indigo theme,
  hover message actions, context menus, keyboard shortcuts, a custom app icon and native
  `UNUserNotificationCenter` notifications (banners with click-to-open-channel, per-channel
  grouping, suppression while you are already viewing a channel).
- **Tiny footprint** — one native binary. The release `.app` is ~5 MB, the DMG ~2.6 MB. With a
  live workspace open the process uses roughly **~90 MB RSS** at idle, measured on macOS arm64
  (the Electron desktop client typically runs hundreds of MB across helper processes).
- **Instant startup** — the last state (teams, channels, timelines, drafts) is cached to disk and
  painted before the network responds, then refreshed in the background.
- **Real-time by design** — collapsed-thread posts, reactions, edits, deletes, typing events,
  presence, channel changes and preferences all stream over the Mattermost WebSocket, with
  exponential-backoff reconnects and gap recovery (`catchUpAfterReconnect`) when the socket
  returns.
- **Offline tolerant** — optimistic pending messages are reconciled with server responses and
  de-duplicated by `pending_post_id`; failed sends stay in the timeline with Retry/Discard.
- **Truly cross-platform core** — `DarkMatterCore`, the test suite and `dmctl` build with no
  third-party dependencies on **macOS, Linux and Windows**. CI runs them on all three.
  *Platform note:* realtime WebSockets currently use `URLSessionWebSocketTask`, which the Linux
  and Windows Swift toolchains ship without libcurl WebSocket support. REST flows, caching,
  optimistic updates and the full store work everywhere (and are exercised live in CI on Linux),
  while live socket streaming is fully supported on macOS today; see [Roadmap](#roadmap).
- **Batteries-included automation** — GitHub Actions CI (unit, integration, packaging) and a
  tag-driven release workflow that produces signed/notarized macOS builds and Linux/Windows
  archives.

## Features (macOS app)

| Area | What works |
| --- | --- |
| Account | Sign in with server URL, login ID/email, password, MFA token; session + state restored on relaunch; sign out; expired-session handling |
| Workspaces | Team switcher; favorites, channels, DMs and group DMs; unread dots and mention badges; channel mute, favorite, read-state |
| Messaging | Grouped timeline with date separators, Markdown rendering, emoji shortcodes, attachments list, optimistic send + retry/discard, drafts per channel, inline editing, delete confirmation, copy text |
| Reactions | Quick-reaction picker, reaction chips with counts, add/remove; echoes of your own realtime reaction events are de-duplicated |
| Threads | Reply count folded onto root posts, side-panel thread view, reply composer with its own draft, live replies |
| Search | Server-side team search, jump to channel or reply in thread |
| Presence | Online/away/DND/offline indicators and self-status switching |
| Notifications | Native banners; modes for mentions + DMs / all messages / off; mute, DND, own-post and viewing-channel suppression |
| Navigation | ⌘K quick switcher, ⌘R refresh, ⇧⌘A mark all read, ⌘⇧F search |
| Settings | Account info, server version, connection state, notification mode, refresh/mark read/sign-out |

The core API already includes file upload/download and avatar endpoints; composer attachments,
channel discovery/creation, and push (when the app is closed) are the next planned additions.
See [Roadmap](#roadmap).

## Why Swift (and not Rust)?

We evaluated three shapes:

1. **Rust + Tauri/egui/iced** — excellent footprint and cross-compilation story, but every OS
   integration (menus, notifications, accessibility, text input, IME, scroll physics, titlebar,
   keychain) becomes glue code or a webview, and the result tends not to feel like a first-class
   native app.
2. **Rust core + native shells per platform** — best raw performance, but requires maintaining
   FFI bindings and three separate UIs, and slows iteration significantly.
3. **Swift everywhere** — Swift 6 toolchains are available on macOS, Linux and Windows; one
   shared, zero-dependency core package compiles for all three. On macOS the shell is 100%
   SwiftUI + AppKit (no webview, no JS runtime, no Electron/Chromium). It is AOT-compiled,
   memory-safe, and integrates directly with system frameworks.

We chose **Swift-first**, with the codebase deliberately split so the choice is not a lock-in:

- `DarkMatterCore` has **no platform-specific UI or Apple-only imports** (Foundation +
  FoundationNetworking only; verified by building and testing in a Linux `swift:6.0-noble`
  container) and is the only thing the app/CLI depend on.
- No third-party packages, no `Package.resolved` supply chain to audit.
- Windows and Linux GUI shells can reuse the same core with either
  [SwiftCrossUI](https://github.com/stackotter/swift-cross-ui) or thin native shells; until then
  `dmctl` provides headless REST access on both platforms (realtime transport for non-Apple
  platforms is the main open core task — a NIO-based or native WebSocket socket behind the
  existing `RealtimeSocket` protocol).

## Repository layout

```
Package.swift                     SwiftPM manifest (macOS 14+; core/dmctl/tests on all platforms)
Sources/
  DarkMatterCore/                 Shared engine (no UI, no third-party dependencies)
    API/                          HTTP transport, typed Mattermost REST client
    Realtime/                     WebSocket transport, event parser, reconnect loop
    Models/                       Tolerant Codable models (User, Team, Channel, Post, …)
    Services/                     ChatStore, NotificationPolicy, ChatCache, SessionStore, grouping
    Support/                      URL normalisation, mention parser, emoji catalog
  DarkMatterApp/                  macOS SwiftUI app
    Views/                        Login, root, main, sidebar, chat, message row, composer, thread, search, quick switcher, settings
    Support/                      MacNotificationService, formatters/theme
  dmctl/                          Headless CLI + live E2E harness
Tests/DarkMatterCoreTests/        48 unit/integration tests + in-memory Mattermost fake server
packaging/macos/                  Info.plist, entitlements, AppIcon.icns
scripts/                          Icon generator, packaging, test-server bootstrap
.github/workflows/                ci.yml (build/test/e2e/artifacts), release.yml (tagged releases)
```

## Getting started

### Requirements

- Swift 6.0+ toolchain (Xcode 16+/26+ on macOS; official Swift toolchains on Linux/Windows).
- macOS 14+ to run the app. If the command-line tools are selected instead of Xcode and `swift
  test` fails to resolve XCTest, run with
  `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`.
- Python 3, curl and a POSIX shell for the helper scripts.

### Build and test

```bash
swift build                      # builds DarkMatterCore, dmctl and (on macOS) the app
swift test                       # 48 unit tests, no network required
scripts/package-macos.sh         # .app + .zip + .dmg in dist/macos
scripts/package-cli.sh linux     # tar.gz for dmctl
scripts/package-cli.sh windows   # zip for dmctl.exe
```

### Run against a local Mattermost

```bash
docker run -d --name dm-mattermost-test -p 8065:8065 \
  -e MM_TEAMSETTINGS_ENABLEOPENSERVER=true \
  -e MM_SERVICESETTINGS_SITEURL=http://localhost:8065 \
  mattermost/mattermost-preview:11.7.18

scripts/bootstrap-test-server.sh          # admin / Password123!, team "acme", channel "engineering"
open "dist/macos/Dark Matter.app"
```

### dmctl

```bash
.build/debug/dmctl help
.build/debug/dmctl login   --server http://127.0.0.1:8065 --login admin --password 'Password123!'
.build/debug/dmctl teams | channels | posts | whoami
.build/debug/dmctl send    --channel <id> "hello from the terminal"
.build/debug/dmctl search  --terms "release"
.build/debug/dmctl watch   --seconds 30

# Full live scenario on macOS: 27 assertions covering sign-in, realtime delivery, optimistic send
# reconciliation, edit, reactions, threads, search, mentions, mute/favorite/status, read receipts.
.build/debug/dmctl e2e --server http://127.0.0.1:8065 --login admin --password 'Password123!'

# REST-only variant (22 assertions) for platforms whose toolchain lacks WebSocket support.
.build/debug/dmctl e2e --server http://127.0.0.1:8065 --login admin --password 'Password123!' --skip-realtime
```

`e2e` creates a second user, drives real REST (+ WebSocket on macOS) traffic, verifies native
notification policy decisions and cleans up after itself. Both variants pass against Mattermost
11.7.18. Unit tests (`swift test`) cover the WebSocket protocol, reconnect/backoff and realtime
store handling on every platform using a scripted socket.

## Architecture notes

**State management.** `ChatStore` is a `@MainActor @Observable` class and the single source of
truth for every UI. It owns optimistic sends/edit state, unread/mention accounting, thread count
folding (idempotent via a bounded `countedReplyIDs` guard), reaction mutation de-duplication,
typing timers and a debounced (400 ms) JSON cache snapshots filtered to exclude pending posts.

**Reconnect strategy.** `MattermostRealtimeClient` connects, sends the `authentication_challenge`
action, emits `.reconnected` on the `hello` after a reconnect and then resumes state. Backoff is
1 s doubling to 30 s with 20% jitter; a 25 s ping keeps NAT/proxy paths alive. On reconnect
`ChatStore.catchUpAfterReconnect` reloads the selected team, channel, thread, preferences and
presence.

**Mattermost 11 compatibility.** Dark Matter targets the current REST surface verified live
against Mattermost 11.7.18: `POST /posts`, `POST /reactions`, `PUT /users/{id}/status` with
`user_id`, `POST /channels/members/me/view`, `POST /channels/members/me/mark_read`, collapsed-thread
post listing (`skipFetchThreads=true&collapsedThreads=true`) and flat `notify_props` updates.
Tolerant `Codable` models accept numeric fields encoded as strings where Mattermost does so.

**Read receipts are best-effort.** The local unread/mention counters clear immediately; server
increments settle asynchronously and are refreshed on reconnect/reload.

## CI/CD and distribution

`.github/workflows/ci.yml` runs on pushes, PRs and manual dispatch:

| Job | Runner | What it does |
| --- | --- | --- |
| `macos` | `macos-15-intel` | debug build, 48 unit tests, packages `.app`/`.zip`/`.dmg`, verifies signature/plist, smoke-launches the binary, uploads artifacts |
| `linux` | `swift:6.0-noble` container | `swift test`, packages `dmctl` tar.gz, smoke-runs it, uploads artifact |
| `windows` | `windows-latest` + WinGet `Swift.Toolchain` | `swift test`, builds `dmctl.exe`, packages zip, uploads artifact |
| `integration` | `swift:6.0-noble` container + `mattermost/mattermost-preview:11.7.18` service | bootstraps server, builds `dmctl`, runs the 22-check live REST `e2e` suite (`--skip-realtime`; full 27-check realtime run is done locally on macOS) |

`.github/workflows/release.yml` runs on `v*` tags and publishes a GitHub Release with:

- `DarkMatter-<version>-macOS.dmg`, `.zip`, and `.sha256`
- `dmctl-<version>-linux-<arch>.tar.gz`
- `dmctl-<version>-windows-x86_64.zip`

### Code signing and notarization

`scripts/package-macos.sh` builds the release binary, assembles the bundle from
`packaging/macos/Info.plist`, and:

1. Codesigns with hardened runtime and `packaging/macos/DarkMatter.entitlements` (network client,
   no sandbox) using `MACOS_SIGN_IDENTITY`. Without it, an ad-hoc signature is applied so local
   builds are still valid for testing.
2. If a Developer ID identity and notarization credentials are present, submits to
   `xcrun notarytool --wait`, then staples and validates the ticket on the `.app`.
3. Produces a `ditto` ZIP and a UDZO DMG (with `/Applications` symlink), signs the DMG, and writes
   SHA-256 checksums.

Configure these repository secrets for signed releases:

| Secret | Purpose |
| --- | --- |
| `MACOS_CERTIFICATE_P12_BASE64` | Base64 of your Developer ID Application `.p12` |
| `MACOS_CERTIFICATE_PASSWORD` | Password of the `.p12` |
| `KEYCHAIN_PASSWORD` | Any strong password for the ephemeral CI keychain |
| `MACOS_SIGN_IDENTITY` | e.g. `Developer ID Application: Your Name (TEAMID)` |
| `APPLE_ID` | Apple ID used for notarization |
| `APPLE_TEAM_ID` | Developer team ID |
| `APPLE_APP_PASSWORD` | App-specific password for notarization |

Without these secrets the workflow still succeeds and publishes ad-hoc-signed macOS builds (users
must approve them in Gatekeeper), plus the CLI archives.

## Security

- Session tokens and cached state live under `~/Library/Application Support/DarkMatter` (or the
  platform's application-support directory) written atomically with `0600` permissions for the
  session file. `URLSession` uses an ephemeral configuration with cookies disabled; the token is
  only sent in the `Authorization` header to the configured server.
- Session storage is abstracted behind `SessionStore`; a Keychain / Windows Credential Manager /
  libsecret implementation is a planned drop-in replacement for `FileSessionStore`.
- TLS is required for non-loopback hosts (`ServerURL.normalize`), with `http://` allowed only for
  localhost/loopback development.

## Roadmap

- Cross-platform realtime transport for Linux/Windows: implement a `RealtimeSocket` backed by a
  WebSocket client/library that does not depend on libcurl's optional WebSocket API (SwiftNIO or
  native TLS/WebSocket), so `dmctl watch`, full `dmctl e2e` and GUI shells stream live events on
  every platform. The default `URLSessionWebSocketTask` socket covers macOS today.
- Windows and Linux GUI shells on top of `DarkMatterCore` (evaluate SwiftCrossUI vs. native
  windowing), sharing the same store and tests.
- Keychain-backed session storage (macOS) and platform credential stores.
- Attachments: composer file picker with image previews (core upload/download already exists).
- Channel browser, channel creation, and custom statuses.
- True background notifications when the app is closed — relies on Mattermost's mobile-style push
  relay or a local notification agent; today the app keeps its WebSocket alive while running and
  delivers native notifications for every non-suppressed event.

## License

[MIT](LICENSE) © 2026 Dark Matter contributors.
