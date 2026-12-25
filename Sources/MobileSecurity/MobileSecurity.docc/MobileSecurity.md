# ``MobileSecurity``

Device integrity checks and screen capture protection for an iOS app.

## Overview

This library has two independent parts.

**Integrity** gives an answer to this question: is it permitted to operate this app
on this device? The library examines the device for a jailbreak, for sideload
indications, for code injection and for a sandbox escape. Then the library reports
the result. Refer to ``PrivacyApplication``.

**Privacy screen** gives an answer to a different question: is it permitted to
capture this content? The library moves each protected view into a secure text
canvas. The system does not include this canvas in a screenshot, in a screen
recording or in the app switcher image. Refer to ``PrivacyScreen``.

> Warning: Do not use this library as the only security control. A jailbreak tool
> can hide itself from each check in this library. Use the result as an indication
> only. Do an equivalent check on the server.

## Getting started

Do these steps:

1. Set the configuration one time. Do this as early as possible at start.
2. Examine the result before you show the first screen.

```swift
import MobileSecurity

// Step 1. Set the configuration.
#if DEBUG
MobileSecurity.configuration.checks = .device   // keep the Simulator usable
#endif
MobileSecurity.configuration.onViolation = { violation in
    Analytics.log("integrity_violation", violation.rawValue)
}

// Step 2. Examine the result.
if case .insecure(let violation) = PrivacyApplication.validateSecurity() {
    window.rootViewController = BlockedViewController(violation: violation)
}
```

To protect a window, call ``PrivacyScreen`` from the scene delegate:

```swift
PrivacyScreen.enableSecurity(at: window, configuration: .warning())
```

Each target keeps its own protection. Remove a protection through the target that
installed it:

```swift
PrivacyScreen.disableSecurity(at: viewController)
```

> Important: Call all ``PrivacyScreen`` methods from the main thread.

## Topics

### Integrity

- ``PrivacyApplication``
- ``Integrity``
- ``IntegrityCheck``
- ``IntegrityViolation``
- ``IntegrityViolationType``
- ``IntegrityReport``

### Privacy screen

- ``PrivacyScreen``
- ``PrivacyScreenConfiguration``

### Configuration

- ``MobileSecurity``
- ``MobileSecurityConfiguration``
- ``ViolationPolicy``
- ``AlertConfiguration``
