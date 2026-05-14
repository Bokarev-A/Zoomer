# Zoom Quick Meeting — Marketplace Listing

## Short Description
*(max 120 characters — вставить в поле "Short Description")*

```
Create instant Zoom meetings from any text field via right-click — one click, link inserted automatically.
```
*(103 символа)*

---

## Long Description
*(вставить в поле "Long Description" / "Overview")*

```
Zoom Quick Meeting is a native macOS menu bar app that lets you create an instant Zoom meeting and insert the join link directly into any text field — with a single right-click.

HOW IT WORKS

1. Right-click in any editable text field (Mail, Notes, Slack, Telegram, TextEdit, etc.)
2. Choose Services → "Create Zoom Meeting"
3. The meeting link is instantly inserted at the cursor position

No copying, no switching apps, no extra steps. The meeting is created and the link is placed exactly where you need it.

KEY FEATURES

• One-click meeting creation via macOS right-click context menu
• Automatic link insertion into the active text field
• Menu bar icon for quick access without context menu
• Customizable insert format: link only / link + password / full custom template
• Meeting settings: waiting room, join before host, password requirement
• Custom meeting topic
• Tokens stored exclusively in macOS Keychain — never on external servers
• Works offline gracefully with clear error notifications

SUPPORTED APPS

Works in any macOS app that supports the Services menu:
Mail, Notes, TextEdit, Slack (native), Telegram (native), Discord, Messages, Bear, Notion (desktop), and many more.

PRIVACY & SECURITY

• Uses OAuth 2.0 with PKCE — no client secret required
• Access and refresh tokens stored only in macOS Keychain
• No analytics, no tracking, no third-party data sharing
• No backend servers — all communication goes directly between your Mac and the Zoom API
• App Sandbox enabled with minimal entitlements

SYSTEM REQUIREMENTS

• macOS 13.0 Ventura or later
• Apple Silicon and Intel (Universal Binary)
• Active Zoom account
```

---

## What data does your app collect or store?
*(поле "Data & Privacy" в форме подачи)*

```
The app stores only OAuth access and refresh tokens in macOS Keychain 
(kSecAttrAccessibleWhenUnlockedThisDeviceOnly). No user data is collected, 
transmitted to third-party servers, or stored anywhere else. 
Tokens are used exclusively to authenticate API requests to api.zoom.us.
```

## Why does your app need each requested scope?

```
meeting:write:meeting — Required to create instant Zoom meetings on behalf of the user 
via POST /users/me/meetings. This is the core functionality of the app.

user:read:user — Required to display the authenticated user's name and email 
in the app's Settings screen (GET /users/me). Used only for UI display purposes.
```

## Does your app store any Zoom user data?

```
No. The app does not store any Zoom user data on external servers or databases. 
OAuth tokens are stored locally in macOS Keychain only and are never transmitted 
to any server other than zoom.us for authentication purposes.
```

## Describe the OAuth flow

```
The app implements OAuth 2.0 Authorization Code flow with PKCE (RFC 7636) 
for enhanced security without requiring a client secret:

1. User clicks "Sign in with Zoom" in the app
2. App starts a temporary HTTP server on 127.0.0.1:3000 (local loopback only)
3. Browser opens the Zoom authorization page
4. User authorizes the app on zoom.us
5. Zoom redirects to http://localhost:3000 with the authorization code
6. App exchanges the code for tokens using PKCE code_verifier
7. Tokens are saved to macOS Keychain
8. The temporary server stops immediately after receiving the code

The local server listens only on 127.0.0.1 (loopback), not on 0.0.0.0, 
making it inaccessible from the network. This follows RFC 8252 
(OAuth 2.0 for Native Apps) best practices.
```
