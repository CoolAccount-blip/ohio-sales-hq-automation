# Caldera

Caldera is a native macOS streaming-site launcher and lightweight browser built with SwiftUI, AppKit, and WebKit.

## Build

- Requires macOS 14 or later.
- Open `Caldera.xcodeproj` in Xcode 15 or later.
- Select the Caldera scheme and run.
- The project uses Swift 5 language mode and has no third-party package dependencies.
- The app is sandboxed and requests outbound network access for website content.

The deployment target remains macOS 14. On macOS 26 and later, the interface can opt into newer system materials where available; earlier systems use standard macOS materials.

## What is implemented

- A dark, native two-pane launcher with Home, Favorites, Sites, Continue Watching, and a site search field.
- Default tiles for YouTube, Netflix, Hulu, Disney+, HBO Max, Prime Video, and Twitch.
- Add/edit website sheet with domain validation, backup SF Symbols, accent color, logo preference, and Favorites.
- Site context menu actions, drag-to-reorder, and drag-to-toggle Favorites.
- Site-owned favicon / Apple touch icon discovery, local caching, and a fallback symbol.
- Persistent WKWebView website storage, so site cookies and local sign-ins persist between app launches.
- Back, Forward, Reload/Stop, Site Home, address/search field, and external browser actions.
- Per-site speed, brightness, contrast, saturation, aspect, and zoom preferences.
- System Picture in Picture request with a floating mini-player fallback.
- Always-on-top and mini-window behavior.
- Corrupt library preservation and backward-compatible decoding of optional fields.

## Honest WebKit and protected-video limitations

Caldera embeds Apple's WebKit view. It is not Safari itself, and it cannot promise the same DRM, HD, or 4K playback support as Safari or Chrome. Netflix, Disney+, Max, Prime Video, and Hulu may restrict playback, resolution, or sign-in flows in an embedded web view. Caldera does not attempt to bypass DRM or copy protection.

To compare a service against Safari:

1. Sign in to the same account in Caldera and Safari.
2. Play the same title on the same network and display.
3. Check whether playback starts, whether audio/video remain synchronized, and what resolution the service reports.
4. Repeat in Safari for each affected service. Use Safari or Chrome directly when the service requires its own browser environment.

Some identity-provider pop-ups (for example, a "Continue with Google" flow) may not complete inside an embedded view. Use the service's email/password sign-in flow when available, or open the site in Safari/Chrome.

## Persistence and privacy

- Caldera stores its own site list and preferences in the current user's Application Support folder.
- Website cookies and local storage are held by WebKit's persistent default website data store for Caldera. They are not shared with Safari.
- "Sign Out of All Sites" clears WebKit website data for Caldera and clears Continue Watching links. Removing a tile alone does not erase website logins.
- If the local library cannot be decoded, Caldera copies the unreadable file to a timestamped `Library.corrupt-*.json` file before starting with default tiles.
- The icon lookup requests the website itself and does not use a third-party icon endpoint.

## Current implementation notes

This is an initial app foundation, not a release-certified streaming browser. Some website-specific video controls, embedded cross-origin players, PiP restrictions, and mini-player page layouts cannot be guaranteed across every provider. Website scripts can change without notice. Test each provider in the target macOS version before relying on it.
