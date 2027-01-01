<p align="center">
  <img src="docs/assets/logo.png" width="96" height="96" alt="Dark Matter logo">
</p>

# Dark Matter

**A fast, beautiful, native Mattermost desktop client.**<br>
**[Website](https://hamed-iam.github.io/darkmatter/) · [Download](https://github.com/hamed-iam/darkmatter/releases/latest)**<br>
Tiny footprint. Instant launch. Eleven themes. No Electron.

[![CI](https://github.com/hamed-iam/darkmatter/actions/workflows/ci.yml/badge.svg)](https://github.com/hamed-iam/darkmatter/actions/workflows/ci.yml)
[![Latest release](https://img.shields.io/github/v/release/hamed-iam/darkmatter)](https://github.com/hamed-iam/darkmatter/releases/latest)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

![Dark Matter — Matrix theme](docs/screenshots/main-matrix.png)

Dark Matter connects straight to your existing Mattermost server — no plugins, no proxy, no forked
backend. Sign in with your server URL and start chatting.

---

## Why you'll like it

- **Truly native on macOS** — built with SwiftUI and AppKit, not a web page in a browser shell.
  It launches in about **0.3 seconds** and sits around **~90–115 MB** of memory with a busy
  workspace open.
- **Feels like your app** — eleven handcrafted themes, each with Light and Dark variants, a global
  Light / Dark / System appearance selector, optional animated backdrops, the theme's accent or six
  accent colors, native notifications, native menus, keyboard shortcuts, and real message bubbles
  where they fit.
- **Small download** — the macOS app is **~6.3 MB** and the installer is **~2.9 MB**. No bundled
  browser runtime.
- **Real-time everything** — new messages, edits, reactions, threads, typing indicators and
  presence update live over the Mattermost WebSocket.
- **Optional AI, on your terms** — connect OpenRouter, OpenAI, Claude, OpenCode, Ollama, or any
  compatible endpoint; use AI bots, composer writing help, and message actions. Credentials stay in
  the macOS Keychain and nothing is sent automatically.
- **Reliable on bad networks** — optimistic sending with retry/discard, automatic reconnects with
  backoff, and background catch-up when the connection returns.
- **Works offline-ish** — your last workspace (channels, timelines, drafts) is cached and shown
  immediately on launch while fresh data loads.

---

## Download & install

Grab the latest release from the **[Releases page](https://github.com/hamed-iam/darkmatter/releases/latest)**.

| Platform | What's available |
| --- | --- |
| **macOS 14+** | `DarkMatter-<version>-macOS.dmg` (drag to Applications) or `.zip` |
| **Linux** | `dmctl` command-line client (`dmctl-<version>-linux-x86_64.tar.gz`) |
| **Windows** | `dmctl` command-line client (`dmctl-<version>-windows-x86_64.zip`) |

> **Note on macOS signing:** Release builds are currently ad-hoc signed rather than notarized by
> Apple, so the first launch needs one extra step: right-click **Dark Matter** in Applications and
> choose **Open**. (The release workflow is ready for Developer ID signing and notarization as soon
> as the signing secrets are configured.)

**Requirements:** macOS 14 Sonoma or later. Works with any reasonably recent Mattermost server
(tested against Mattermost 11.7).

---

## Themes

Make it yours: open **Settings → Appearance** (or press **⌘,**). Pick one of eleven themes, then
choose **Light**, **Dark**, or **System** appearance. System follows your macOS appearance
automatically and updates live when macOS switches. Switching appearance never changes your
selected theme, and your theme, appearance, accent, and animation preference are remembered across
launches. Every light/dark pairing is tuned for readable contrast and comfortable typography.

### Signature themes

| Theme | Light | Dark |
| --- | --- | --- |
| **iMessage** · Clean bubbles & Apple blue | <img src="docs/screenshots/themes/imessage-light.jpg" width="360" alt="iMessage theme, light appearance"> | <img src="docs/screenshots/themes/imessage-dark.jpg" width="360" alt="iMessage theme, dark appearance"> |
| **One Piece** · Parchment, gold & open seas | <img src="docs/screenshots/themes/one-piece-light.jpg" width="360" alt="One Piece theme, light appearance"> | <img src="docs/screenshots/themes/one-piece-dark.jpg" width="360" alt="One Piece theme, dark appearance"> |
| **Demon Slayer** · Washi paper & flame | <img src="docs/screenshots/themes/demon-slayer-light.jpg" width="360" alt="Demon Slayer theme, light appearance"> | <img src="docs/screenshots/themes/demon-slayer-dark.jpg" width="360" alt="Demon Slayer theme, dark appearance"> |
| **Solo Leveling** · Abyss blue & monarch glow | <img src="docs/screenshots/themes/solo-leveling-light.jpg" width="360" alt="Solo Leveling theme, light appearance"> | <img src="docs/screenshots/themes/solo-leveling-dark.jpg" width="360" alt="Solo Leveling theme, dark appearance"> |
| **Sakura** · Soft pink & drifting petals | <img src="docs/screenshots/themes/sakura-light.jpg" width="360" alt="Sakura theme, light appearance"> | <img src="docs/screenshots/themes/sakura-dark.jpg" width="360" alt="Sakura theme, dark appearance"> |
| **Gotham** · Bat-signal noir | <img src="docs/screenshots/themes/gotham-light.jpg" width="360" alt="Gotham theme, light appearance"> | <img src="docs/screenshots/themes/gotham-dark.jpg" width="360" alt="Gotham theme, dark appearance"> |
| **Matrix** · Phosphor green & digital rain | <img src="docs/screenshots/themes/matrix-light.jpg" width="360" alt="Matrix theme, light appearance"> | <img src="docs/screenshots/themes/matrix-dark.jpg" width="360" alt="Matrix theme, dark appearance"> |

### Classic themes

| Theme | Light | Dark |
| --- | --- | --- |
| **Midnight** · Deep indigo calm (default) | <img src="docs/screenshots/themes/midnight-light.jpg" width="360" alt="Midnight theme, light appearance"> | <img src="docs/screenshots/themes/midnight-dark.jpg" width="360" alt="Midnight theme, dark appearance"> |
| **Graphite** · Neutral charcoal | <img src="docs/screenshots/themes/graphite-light.jpg" width="360" alt="Graphite theme, light appearance"> | <img src="docs/screenshots/themes/graphite-dark.jpg" width="360" alt="Graphite theme, dark appearance"> |
| **AMOLED** · True black for OLED displays | <img src="docs/screenshots/themes/amoled-light.jpg" width="360" alt="AMOLED theme, light appearance"> | <img src="docs/screenshots/themes/amoled-dark.jpg" width="360" alt="AMOLED theme, dark appearance"> |
| **Daylight** · Crisp sky light | <img src="docs/screenshots/themes/daylight-light.jpg" width="360" alt="Daylight theme, light appearance"> | <img src="docs/screenshots/themes/daylight-dark.jpg" width="360" alt="Daylight theme, dark appearance"> |

- **Global appearance** — Light, Dark, or System, independent of the selected theme.
- **Accents** — use the theme's own accent, or override it with Indigo, Violet, Blue, Teal, Pink, or Amber.
- **Animate backgrounds** — turn on subtle, theme-matched motion in **Settings → Appearance**: Matrix
  digital rain, One Piece swells, Demon Slayer embers and flame glow, Solo Leveling rune gates,
  Sakura petals and sparkles, Gotham rain and fog, plus gentle gradients and starfields for the
  classic themes. Animation is off automatically when macOS **Reduce Motion** is enabled and pauses
  when Dark Matter is inactive. Motion is composited with Core Animation on the GPU, so it stays
  nearly invisible in CPU usage; turn the toggle off for a completely still backdrop.
- **Distinctive details** — message bubbles for iMessage and Sakura and custom vector backdrops:
  iMessage/Graphite aurora gradients, One Piece sailing ship, compass and layered seas, Demon Slayer
  checkered motif, flames and embers, Solo Leveling portal rings, Sakura blossoms and drifting
  petals, Gotham bat-signal and skyline, and Matrix katakana-style digital rain over a perspective
  grid.

All theme artwork is original, resolution-independent vector work drawn in code. Official
franchise logos and character artwork remain the property of their respective rights holders, so
none are bundled; the themes evoke each world through colour, type, motifs and motion without
redistributing copyrighted assets.

<p align="center">
  <img src="docs/screenshots/settings-appearance.png" width="46%" alt="Appearance settings — dark">
  &nbsp;
  <img src="docs/screenshots/settings-appearance-light.png" width="46%" alt="Appearance settings — light">
</p>

### Login, in both moods

<p align="center">
  <img src="docs/screenshots/login-dark.jpg" width="46%" alt="Gotham dark login screen">
  &nbsp;
  <img src="docs/screenshots/login-light.jpg" width="46%" alt="Sakura light login screen">
</p>

### Settings, in one place

Open **Settings** with **⌘,** to configure Dark Matter. The window is organized into eleven focused tabs, and every preference is applied immediately and remembered across launches.

| Tab | What you can do |
| --- | --- |
| **Profile** | Update your display name, title, first/last name, username or email (when your server permits it), upload or reset your profile photo, and change your availability. |
| **Notifications** | Choose what triggers desktop alerts, toggle sounds and message previews, manage keyword alerts, and check macOS notification permission. |
| **Appearance** | Pick a theme and Light / Dark / System appearance, accent color, and background animation. |
| **Messaging** | Control Enter-to-send, Markdown rendering, emoji shortcodes, message grouping, date separators, typing indicators, search previews, link previews, and 24-hour time. |
| **AI** | Connect AI providers — OpenRouter, OpenAI, Claude, OpenCode, Ollama, or a custom OpenAI-compatible endpoint — with Keychain-stored credentials, model selection, provider capabilities, connection tests and disconnect controls. Configure the default provider, context sharing, writing and message actions, and create or manage AI bots. |
| **Integrations** | Connect GitHub, GitLab, Jira, or custom external services with Keychain-stored credentials, configurable base URLs and accounts, supported capabilities, connection tests, disconnect controls, and a clear separation from Mattermost server-managed plugins and apps. |
| **Sidebar & Navigation** | Show or hide Favorites, Channels and Direct Messages; toggle channel icons and unread indicators; choose channel sort order. |
| **Privacy & Security** | Manage typing indicators, review active Mattermost sessions and revoke them, and sign out of this device. |
| **Advanced** | Inspect and clear the local cache, view connection diagnostics, and copy a diagnostic report. |
| **Accessibility** | Adjust font size and density, enable high contrast, reduce or disable background motion, and toggle keyboard shortcut hints. |
| **About** | See app and server details, copy diagnostics, check for updates, install updates in-app, revisit the What’s New changelog, and read the license. |

**Client-side vs. server-side:** Profile changes, presence, sessions and profile photos are sent to your Mattermost server and may be restricted by server policy or SSO. Appearance, accessibility, messaging, sidebar, notification delivery and cache preferences are stored locally on this Mac and do not change your server settings. Keyword matching and notification choices happen on this device, so they work even when a server doesn't offer custom keyword rules.

**AI & integrations stay local:** AI provider settings and client integration connections are configured on this Mac. Credentials are stored in the macOS Keychain — never in plain text or app preferences — and are not synced to Mattermost. These client-side connections are separate from plugins and apps installed on your Mattermost server, which are shown separately in **Settings → Integrations**.

<p align="center">
  <img src="docs/screenshots/settings-profile.png" width="46%" alt="Profile settings">
  &nbsp;
  <img src="docs/screenshots/settings-notifications.png" width="46%" alt="Notification settings">
</p>

---

## What's inside

### Chat that keeps up

![Threads](docs/screenshots/thread-view.png)

- Markdown messages, emoji shortcodes, attachments, grouped messages and date separators
- Threads with reply counts and a side-panel conversation view; click a message to open its thread
- Emoji reactions — quick reactions plus a searchable emoji picker
- Edit, delete, copy, and retry failed messages
- Per-channel drafts that survive switching channels and restarting the app
- Server-side search that jumps straight to the channel or thread reply
- Direct and group messages, favorites, mute, unread dots and mention badges
- Presence (online / away / do not disturb / offline) with one-click status switching

### Rich composer

The message box is a compact Markdown editor with a formatting toolbar, syntax-highlighted code blocks, emoji picker, link previews, attachments, message priority, and live preview.

- **Formatting toolbar:** Bold (`⌘B`), Italic (`⌘I`), Strikethrough (`⇧⌘X`), Heading (`⌥⌘1`), Quote, Inline code (`⌘E`), Code block (`⇧⌘E`), bulleted and numbered lists, and links (`⇧⌘K`).
- **Markdown everything:** fenced code blocks render with lightweight syntax highlighting; inline Markdown, lists, quotes, and headings render in messages and the composer preview toggle.
- **Emoji picker and link previews:** searchable emoji grid plus rich link preview cards for URLs in your draft.
- **Attachments:** drag files onto the composer or use the paperclip. Previews show upload progress, errors, retry, and remove actions; posts support up to five attachments, matching Mattermost.
- **Message priority:** choose Standard, Important, or Urgent; priority maps to Mattermost post metadata and survives retries.
- **Send:** `⌘↩` sends from anywhere in the composer; Enter-to-send remains configurable in Messaging settings.
- **AI writing assistant:** with a provider connected, the sparkles button offers Improve, Fix grammar, Rewrite professionally, Shorter, Clearer, Change tone, Translate, and custom instructions. Suggestions open in an editable review step and are applied to the draft only when you confirm — never automatically.

### AI bots and message actions

- **AI bots in the sidebar:** configure multiple bots with their own name, avatar, personality, instructions, provider and model. Bots appear in a dedicated sidebar section when a compatible provider is ready and open their own conversations, with usage and error feedback.
- **Message AI actions:** individual messages offer Summarize message or conversation, Explain, Improve, Rewrite, Extract action items, Translate, and Ask AI in the message action menu, plus sharing a message with any configured bot. Results are editable before you copy or close them.
- **Optional by design:** Dark Matter remains fully functional without an AI provider; every AI surface can be enabled or disabled in Settings → AI, and credentials stay in the macOS Keychain.

### Quick switcher

![Quick switcher](docs/screenshots/quick-switcher.png)

Press **⌘K** to jump anywhere in your workspace. Search both **people** and **channels**: the People section appears as you type, including teammates you haven’t messaged yet, while channels keep their icons, favorites and unread indicators. Move through results with **↑/↓**, press **Enter** to open the selected item, and **Esc** to close. Selecting a person opens your existing conversation or starts a new direct message, switches to it, and immediately focuses the message composer so you can start typing without clicking. Existing channel navigation works exactly as before, and a helpful empty state appears when nothing matches.

### Native notifications

- Native macOS banners with click-to-open-channel support
- Notification modes: **Mentions & DMs**, **All messages**, or **Off**
- Smart suppression: muted channels, the channel you're looking at, your own posts, and Do Not
  Disturb status never nag you

### In-app updates

Dark Matter checks GitHub Releases periodically (roughly every six hours) and shows a small, non-intrusive banner when a newer version is available. The banner includes the release version and a short summary, with **Download & Install**, **Later**, and **Skip Version** actions. Downloads report progress, then move through verification and installation status; if anything fails you can retry safely, and dev builds that aren’t packaged `.app` bundles get a clear manual-download message.

After an update installs and Dark Matter restarts, a **What’s New** sheet appears automatically with the release changelog. Dismiss it with Done, or revisit it any time from **Settings → About → What’s New**. You can also trigger **Check for Updates** manually from the app menu or the About tab. The same update controls and installation progress are available right in About.

### Keyboard shortcuts

| Shortcut | Action |
| --- | --- |
| **⌘K** | Quick switcher |
| **⌘R** | Refresh |
| **⇧⌘A** | Mark all as read |
| **⌘⇧F** | Search |
| **⌘,** | Settings |

---

## Benchmarks

Measured on Apple silicon (arm64), release build, macOS 26.2, against a Mattermost 11.7 server
with a realistic workspace (several channels, DMs and threads).

| Metric | Dark Matter | Notes |
| --- | --- | --- |
| App bundle size | **6.1 MB** | Single native binary + icon |
| macOS installer (DMG) | **2.8 MB** | ZIP is 2.4 MB |
| Launch to window onscreen | **~0.3 s** | Median of 3 runs: 309 / 330 / 291 ms |
| Memory (RSS), workspace open | **~90–115 MB** | After initial load; 0% CPU at idle |
| Unit tests | **66 passing** | No network required |
| Live end-to-end checks | **27 passing** | Real Mattermost 11 server, real REST + WebSocket |

For context: Electron-based desktop clients ship a full Chromium runtime, so their installers are
typically well over 100 MB and they commonly use several hundred MB of RAM. Dark Matter is a
native app — there is no browser inside.

---

## Getting started

1. **Download** the app from [Releases](https://github.com/hamed-iam/darkmatter/releases/latest)
   and install it.
2. **Enter your server URL**, email or username, and password. If your account uses MFA, click
   *Use a two-factor code*.
3. **Chat.** Your favorites and most recent channel are opened automatically.

### Try it locally (optional)

Spin up a throwaway Mattermost 11 server and a demo workspace:

```bash
docker run -d --name dm-mattermost -p 8065:8065 \
  -e MM_TEAMSETTINGS_ENABLEOPENSERVER=true \
  -e MM_SERVICESETTINGS_SITEURL=http://localhost:8065 \
  mattermost/mattermost-preview:11.7.18

scripts/bootstrap-test-server.sh
# Server: http://localhost:8065 · user: admin · password: Password123!
```

---

## dmctl (command line)

Every release includes `dmctl`, a small headless client for quick checks, scripting, and
automation. The same executable is used for our live end-to-end tests.

```bash
dmctl login   --server https://chat.example.com --login you@example.com --password '…'
dmctl teams
dmctl channels
dmctl posts   --channel <channel-id>
dmctl send    --channel <channel-id> "hello from the terminal"
dmctl search  --terms "release"
dmctl watch   --seconds 30
```

On macOS, `dmctl` reuses the app's session, so after signing in to the app you can run `dmctl teams`
immediately. On Linux and Windows, `dmctl` covers all REST operations; live WebSocket streaming is
currently macOS-only (see [Platform support](#platform-support)).

---

## Platform support

| Platform | Native app | Core + tests | CLI | Live WebSocket |
| --- | --- | --- | --- | --- |
| **macOS 14+** | ✅ SwiftUI app | ✅ | ✅ | ✅ |
| **Linux** | 🚧 in development | ✅ (CI) | ✅ | 🚧 transport pending |
| **Windows** | 🚧 in development | ✅ (CI) | ✅ | 🚧 transport pending |

The shared engine builds and passes its full test suite on macOS, Linux and Windows. The current
Swift toolchains on Linux and Windows ship a libcurl without WebSocket support, so realtime
streaming on those platforms needs a different WebSocket transport; REST, caching, search and the
CLI already work. Native Windows and Linux GUIs will sit on top of the same engine.

### Roadmap

- Cross-platform WebSocket transport (SwiftNIO or native TLS) → realtime on Linux & Windows
- Windows and Linux native GUI shells
- Keychain-backed session storage on macOS
- File attachments: picker, drag & drop, image previews
- Channel browser and channel creation
- Custom statuses and notification scheduling

---

## Development

```bash
swift build                     # core, dmctl and (on macOS) the app
swift test                      # 66 unit tests, no network needed
scripts/package-macos.sh        # build .app, .zip and .dmg into dist/macos
scripts/package-cli.sh linux    # package dmctl for Linux
```

If your Mac has command-line tools selected instead of Xcode and `swift test` cannot find XCTest,
prefix commands with `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`.

Run the full live test suite (creates a second user, drives real REST + WebSocket traffic, cleans
up after itself):

```bash
swift build --product dmctl
.build/debug/dmctl e2e --server http://127.0.0.1:8065 --login admin --password 'Password123!'
```

### Continuous integration & releases

Every push and pull request runs GitHub Actions:

- **macOS** — build, 66 unit tests, package `.app`/`.zip`/`.dmg`, verify signature and launch
- **Linux** — unit tests, package and smoke-test `dmctl`
- **Windows** — unit tests, build and package `dmctl.exe`
- **Live integration** — real Mattermost 11 server, bootstrap demo workspace, run `dmctl e2e`

Pushing a tag like `v0.6.0` runs the release workflow, which builds and publishes all artifacts to
GitHub Releases. For signed and notarized macOS builds, add these repository secrets:
`MACOS_CERTIFICATE_P12_BASE64`, `MACOS_CERTIFICATE_PASSWORD`, `KEYCHAIN_PASSWORD`,
`MACOS_SIGN_IDENTITY`, `APPLE_ID`, `APPLE_TEAM_ID`, `APPLE_APP_PASSWORD`.

<details>
<summary><strong>How it's built (for the curious)</strong></summary>

```
Sources/DarkMatterCore/   Shared engine — REST client, WebSocket client, state store, cache, notification policy
Sources/DarkMatterApp/    macOS SwiftUI app — views, themes, native notifications
Sources/dmctl/            Headless CLI + live end-to-end test harness
Tests/                    66 unit tests with an in-memory Mattermost server
```

- **One engine, many UIs.** `ChatStore` is the single source of truth for the app and CLI. It
  handles optimistic updates, unread accounting, thread reply folding, reconnects and background
  catch-up, debounced caching, and notification decisions.
- **Why Swift?** It gives a zero-dependency engine that compiles for macOS, Linux and Windows, and
  a 100% native macOS shell with no webview, no JavaScript runtime and no third-party packages.
  Rust + Tauri or Rust + native shells were considered, but they either introduce a webview or
  require maintaining FFI and separate UIs. The shared core keeps the door open for native Windows
  and Linux shells later.
- **Mattermost 11 ready.** Uses the current REST endpoints (`POST /posts`, `POST /reactions`,
  `POST /channels/members/me/mark_read`, collapsed-thread post loading) verified live against
  Mattermost 11.7.18.
- **Security.** Tokens and cached state are stored under Application Support with `0600`
  permissions; sessions are abstracted behind a `SessionStore` (Keychain backend is on the
  roadmap). Non-loopback servers require HTTPS. Cookies are disabled and tokens are sent only in
  the `Authorization` header to the configured server.

</details>

---

## License

[MIT](LICENSE) © 2026 Dark Matter contributors.

Dark Matter is an independent project and is not affiliated with Mattermost, Inc.
