# AuthTrustIndicator (MVP)

A minimal AppKit menu bar utility that indicates whether a trusted macOS authentication process is active.

## MVP behavior

- Gray icon: idle
- Green icon: trusted auth process detected (`SecurityAgent` / `SecurityAgentHelper`)
- No Dock icon (`NSApplication.ActivationPolicy.accessory`)

## Run the app

```bash
cd AuthTrustIndicator
swift run AuthTrustIndicator
```

## Run tests

```bash
cd AuthTrustIndicator
swift test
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
swift run AuthTrustIndicator
```

## Project layout

```text
AuthTrustIndicator/
  Package.swift
  README.md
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
