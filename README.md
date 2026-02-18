# AuthTrustIndicator (MVP)

A minimal AppKit menu bar utility that indicates whether a trusted macOS authentication process is active.

## Features

- Gray lock icon: idle
- Green lock icon: trusted auth process detected (`SecurityAgent` / `SecurityAgentHelper`)
- No Dock icon (`NSApplication.ActivationPolicy.accessory`)
- Optional green outline around the active trusted auth dialog window
- Menu preferences include:
  - `Accessibility permission granted` status line
  - `Show icon when idle`
  - `Highlight auth window`
  - `Launch at login`

## Build and run the app bundle

```bash
cd AuthTrustIndicator
make run
```

This builds `dist/AuthTrustIndicator.app` and launches it with `open`.

The app uses Accessibility APIs for auth-window visibility checks. On first launch, macOS may prompt for permission in `System Settings > Privacy & Security > Accessibility`.
If the app does not appear automatically, add `/path/to/AuthTrustIndicator/dist/AuthTrustIndicator.app` manually with the `+` button.

`Launch at login` is configured from the app menu and writes a user LaunchAgent in `~/Library/LaunchAgents`.

## Build only (no launch)

```bash
cd AuthTrustIndicator
make build-app
```

## Run tests

```bash
cd AuthTrustIndicator
make test
```

## Code signing and notarization

`make build-app` uses ad-hoc signing by default, which is suitable for local development.

For distribution, use `make build-prod`, which expects:
- A `Developer ID Application` certificate installed in the keychain.
- A notarytool keychain profile configured.

Create a notarytool profile once:

```bash
xcrun notarytool store-credentials "AUTH_TRUST_NOTARY" \
  --apple-id "<apple-id>" \
  --team-id "<team-id>" \
  --password "<app-specific-password>"
```

Build, sign, notarize, and staple:

```bash
cd AuthTrustIndicator
security find-identity -v -p codesigning
SIGNING_IDENTITY="Developer ID Application: Example, Inc. (TEAMID)" \
NOTARY_KEYCHAIN_PROFILE="AUTH_TRUST_NOTARY" \
make build-prod
make sign-check
```

## Debug logging

Enable monitor debug logs:

```bash
defaults write com.authtrustindicator.app debugLogging -bool YES
```

Stream logs:

```bash
/usr/bin/log stream --style compact --debug --predicate 'subsystem == "com.authtrustindicator.app" AND category == "AuthProcessMonitor"'
```

Disable debug logs:

```bash
defaults delete com.authtrustindicator.app debugLogging
```

## Open in Xcode

```bash
cd AuthTrustIndicator
open Package.swift
```

## Clone and run

```bash
git clone https://github.com/<your-org>/AuthTrustIndicator.git
cd AuthTrustIndicator
make run
```

## Project layout

```text
AuthTrustIndicator/
  Package.swift
  Makefile
  README.md
  scripts/
    build_app.sh
    build_prod.sh
    run_app.sh
  Sources/
    AuthTrustCore/
      AuthState.swift
      AuthProcessDetector.swift
    AuthTrustIndicator/
      main.swift
      AppDelegate.swift
      AuthState.swift
      LaunchAtLoginManager.swift
      AuthProcessMonitor.swift
      AuthWindowHighlighter.swift
      StatusItemController.swift
  Tests/
    AuthTrustCoreTests/
      AuthProcessDetectorTests.swift
```
