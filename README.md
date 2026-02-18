# AuthTrustIndicator (MVP)

A minimal AppKit menu bar utility that indicates whether a trusted macOS authentication process is active.

## MVP behavior

- Gray icon: idle
- Green icon: trusted auth process detected (`SecurityAgent` / `SecurityAgentHelper`)
- No Dock icon (`NSApplication.ActivationPolicy.accessory`)

## Build and run the app bundle

```bash
cd AuthTrustIndicator
make run
```

This builds `dist/AuthTrustIndicator.app` and launches it with `open`.

The app uses Accessibility APIs for auth-window visibility checks. On first launch, macOS may prompt you to allow Accessibility access in `System Settings > Privacy & Security > Accessibility`.
If it does not appear automatically, add `/path/to/AuthTrustIndicator/dist/AuthTrustIndicator.app` manually with the `+` button.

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
    run_app.sh
  Sources/
    AuthTrustCore/
      AuthState.swift
      AuthProcessDetector.swift
    AuthTrustIndicator/
      main.swift
      AppDelegate.swift
      AuthState.swift
      AuthProcessMonitor.swift
      StatusItemController.swift
  Tests/
    AuthTrustCoreTests/
      AuthProcessDetectorTests.swift
```
