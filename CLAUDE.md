# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

**Zoomer** — native macOS menu bar app (LSUIElement) that creates instant Zoom meetings via right-click Services menu. Stack: Swift 5.9+, SwiftUI + AppKit, macOS 13.0+, Universal Binary.

The Xcode project lives in `ZoomQuickMeeting/` and is generated via **xcodegen** from `ZoomQuickMeeting/project.yml`. Source directories keep the original `ZoomQuickMeeting/` name; the product name is `Zoomer`.

## Essential Commands

```bash
# Regenerate Xcode project after editing project.yml or adding files
cd ZoomQuickMeeting && xcodegen generate

# Type-check all sources (no Xcode required)
SDK=$(xcrun --sdk macosx --show-sdk-path)
swiftc -typecheck -sdk "$SDK" -target arm64-apple-macosx13.0 \
  -strict-concurrency=complete \
  ZoomQuickMeeting/Models/*.swift \
  ZoomQuickMeeting/Services/*.swift \
  ZoomQuickMeeting/App/*.swift \
  ZoomQuickMeeting/Views/*.swift

# Validate .strings files
plutil -lint ZoomQuickMeeting/Resources/en.lproj/Localizable.strings

# Full release build (requires Developer ID + notarytool credentials)
./build.sh
```

Build/test via Xcode: open `ZoomQuickMeeting/ZoomQuickMeeting.xcodeproj` → `⌘R` / `⌘U`.

## Architecture

### Data flow for meeting creation

```
User: right-click → Services → "Создать Zoom-встречу"
  AppDelegate.createZoomMeeting(_:userData:error:)  ← NSService handler (synchronous!)
    RunLoop.run() loop (25s timeout)  ← keeps main thread alive for async Task
      ZoomAPIClient.createMeeting()
        OAuthManager.getValidToken()  ← auto-refresh if expired
          KeychainManager.loadToken() ← in-memory cache, Keychain only on first call
        POST /users/me/meetings
      → fills NSPasteboard (macOS inserts text automatically)
      → duplicates to NSPasteboard.general (fallback)
```

**Critical NSService constraint:** macOS calls the service handler synchronously and reads the pasteboard immediately on return. The `RunLoop.run(mode:before:)` loop in `AppDelegate.createZoomMeeting` is mandatory — without it the pasteboard is empty when macOS reads it.

### OAuth flow

`OAuthManager.startOAuthFlow()` orchestration:
1. `LocalCallbackServer.start()` — binds `NWListener` on `127.0.0.1:3000`, **awaits `.ready` state** before proceeding (prevents ERR_CONNECTION_REFUSED race)
2. Opens browser → Zoom OAuth page
3. `LocalCallbackServer.waitForAuthorizationCode()` — awaits incoming GET request
4. `sendSuccessResponse` uses `.contentProcessed` callback to cancel connection only **after** HTML is fully sent
5. Token saved to Keychain via `KeychainManager`

### Key concurrency rules

- `OAuthManager`, `ZoomAPIClient`, `ErrorHandler`, `AppDelegate` are all `@MainActor`
- `KeychainManager`, `LocalCallbackServer`, `TextInsertionService` are `@unchecked Sendable` (thread-safe via `NSLock`)
- `SWIFT_STRICT_CONCURRENCY: complete` is enforced — all new code must be warning-free
- `MockURLProtocol.requestHandler` uses `nonisolated(unsafe)` (tests are sequential)

### Token lifecycle

`KeychainManager` maintains an in-memory `cachedToken` — Keychain is only read once per session. On `saveToken`/`deleteToken` the cache is updated synchronously under `NSLock`. This prevents repeated Keychain access dialogs.

`OAuthToken.isExpired` checks `createdAt + expiresIn - 60s`. `ZoomAPIClient.createMeeting` retries once with `forceRefresh: true` on HTTP 401 before propagating the error.

## Testing

Tests use `MockURLProtocol` — a `URLProtocol` subclass that intercepts all requests in a custom `URLSession`:

```swift
// Pattern for every network test
session = MockURLProtocol.makeSession()
client = ZoomAPIClient(session: session)   // or OAuthManager(session:)
MockURLProtocol.respond(statusCode: 200, json: [...])
```

`KeychainManagerTests` hit the real Keychain — each test cleans up in `tearDown`. Run tests individually in Xcode via the test navigator or `⌘U`.

## Localization

- Base language: **Russian** (strings live in source code as-is)
- English translations: `ZoomQuickMeeting/Resources/en.lproj/Localizable.strings`
- NSService menu item name localized via `en.lproj/InfoPlist.strings`
- In SwiftUI: `Text("Russian string")` auto-looks up in `Localizable.strings`
- In non-SwiftUI: use `NSLocalizedString("key", comment: "")` or the private `L()` helper in `AppDelegate`/`ErrorHandler`
- **Double-quotes inside `.strings` values must be escaped as `\"`**

## Important Config

- **`AppConstants.zoomClientID`** (`Constants.swift`) — the Zoom Public Client ID embedded in the binary. Override via UserDefaults key `zoom_client_id_override` for forks.
- **`NSPortName: Zoomer`** in `Info.plist` — changing this re-registers the macOS Service; users must re-enable it in System Settings → Keyboard → Shortcuts → Services.
- **Entitlements** (`ZoomQuickMeeting.entitlements`): `network.client` + `network.server` (for localhost OAuth server). `network.server` is required for `NWListener`.
- `SecAccessCreate("Zoomer", nil, &access)` in `KeychainManager` creates an open ACL (any app can read without prompting). This is intentional for dev builds; with Developer ID signing the ACL is stable and this is a no-op.

## Release

```bash
# Setup once
xcrun notarytool store-credentials "AC_PASSWORD" \
  --apple-id "..." --team-id "XXXXXXXXXX" --password "xxxx-xxxx-xxxx-xxxx"

# Edit ExportOptions.plist — replace XXXXXXXXXX with your Team ID

./build.sh   # → build/ZoomQuickMeeting.dmg (signed + notarized)
```
