# MobileSecurity

Device integrity checks and screen capture protection for iOS and Android.

| Item | Data |
|---|---|
| Issue | 1.0.0 |
| Language | Simplified Technical English (ASD-STE100) |
| Applicable to | iOS 15.0 and later, Android API 24 and later |

---

## 1. General

### 1.1 Purpose

This library does two functions:

- It examines the device for integrity faults.
- It prevents the capture of the screen.

The iOS library is a Swift package. The Android library is a Gradle module.
The two libraries have the same set of commands.

### 1.2 Functions

| Function | iOS | Android |
|---|---|---|
| Integrity check | Yes | Yes |
| Screenshot and recording block | Yes | Yes |
| App switcher image hidden | Yes | Yes |
| Capture state callback | Yes | Yes (API 34 and later) |
| Messages in English and Vietnamese | Yes | Yes |

### 1.3 Limits of the checks

> **WARNING: DO NOT USE THIS LIBRARY AS THE ONLY SECURITY CONTROL.**
> A jailbreak tool or a root tool can hide itself from all the checks in this
> library. Use each result as an indication only. Do an equivalent check on the
> server.

---

## 2. iOS

### 2.1 Requirements

- iOS 15.0 or later
- Swift 5.9 or later
- Xcode 15 or later

### 2.2 Installation with Xcode

1. Select **File > Add Package Dependencies**.
2. Put this URL in the search field:
   `https://github.com/hartzedstory/MobileSecurity.git`
3. Select the `MobileSecurity` library.
4. Click **Add Package**.

### 2.3 Installation with a package manifest

Add these lines to `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/hartzedstory/MobileSecurity.git", from: "1.0.0")
],
targets: [
    .target(
        name: "MyApp",
        dependencies: [
            .product(name: "MobileSecurity", package: "MobileSecurity")
        ]
    )
]
```

### 2.4 Integrity check

Do these steps:

1. Set the configuration one time. Do this as early as possible at start.
2. Examine the result before you show the first screen.

```swift
import MobileSecurity

// Step 1. Set the configuration.
#if DEBUG
MobileSecurity.configuration.checks = .device        // all checks except .simulator
#else
MobileSecurity.configuration.checks = .all
#endif

MobileSecurity.configuration.onViolation = { violation in
    Analytics.log("integrity_violation", violation.rawValue)
}

// Step 2. Examine the result.
switch PrivacyApplication.validateSecurity() {
case .secured:
    window.rootViewController = HomeViewController()
case .insecure(let violation):
    window.rootViewController = BlockedViewController(message: violation.message)
}
```

`validateSecurity()` stops at the first check that fails. To find all the faults,
use `audit()`. Use `audit()` for telemetry data. Also use `audit()` to find which
check fails on a given device.

```swift
let report = PrivacyApplication.audit()
print(report.isSecure, report.violations.map(\.rawValue))
```

### 2.5 Available checks

| `IntegrityCheck` | The library finds |
|---|---|
| `.simulator` | The app operates in the iOS Simulator |
| `.sideloaded` | A reply from the Cydia, Sileo, Zebra or Filza URL scheme |
| `.suspiciousApps` | A known jailbreak app or sideload app on the disk |
| `.suspiciousSystemPaths` | A path that is only on a changed system |
| `.writableSystemPaths` | The process can write out of its sandbox |
| `.suspiciousSymlinks` | A symbolic link in the position of a system directory |
| `.injectedLibraries` | Substrate, libhooker or Frida in the list of loaded images |
| `.forkable` | A successful `fork()`, thus the sandbox is not in force |

Two sets are available: `.all` and `.device`. The `.device` set contains all the
checks except `.simulator`. To make a different set, use set operations:

```swift
MobileSecurity.configuration.checks = IntegrityCheck.all.subtracting([.forkable, .simulator])
```

> **CAUTION: ADD THE URL SCHEMES TO `Info.plist`.**
> `canOpenURL(_:)` gives a correct reply only for a declared scheme. If you do not
> declare the schemes, the `.sideloaded` check cannot find a fault.

```xml
<key>LSApplicationQueriesSchemes</key>
<array>
  <string>cydia</string><string>sileo</string><string>zbra</string>
  <string>filza</string><string>undecimus</string><string>activator</string>
</array>
```

The same list is available at run time as `IntegrityCheck.sideloadQuerySchemes`.

### 2.6 Violation policy

`MobileSecurity.configuration.violationPolicy` selects the action after a fault.

| Policy | Action |
|---|---|
| `.report` (default) | The library calls `onViolation` and returns. Your app selects the action. |
| `.alert` | The library shows an alert. The app stops when the user closes the alert. |
| `.terminate` | The library stops the app immediately. |

> **CAUTION: DO NOT USE `.alert` OR `.terminate` IN AN APP STORE BUILD.**
> These two policies call `exit(0)`. App Review rejects an app that stops itself,
> because the result looks the same as a crash. Refer to
> [Guideline 2.5.1](https://developer.apple.com/app-store/review/guidelines/#software-requirements).
> Use `.report` and show your own screen. As an alternative, set
> `AlertConfiguration.terminatesOnDismiss = false`. The library then shows the
> alert but does not stop the app.

### 2.7 Privacy screen

Each target keeps its own protection. You can protect a window and a view in that
window at the same time. Remove each protection through its own target.

| Call | Effect |
|---|---|
| `disableSecurity(at: view)` | Removes the protection of one view |
| `disableSecurity(at: viewController)` | Removes the protection of one screen |
| `disableSecurity()` | Removes all the protections |

#### 2.7.1 Protection of a window

This procedure protects the window and all content that the app shows above it.

```swift
func scene(_ scene: UIScene, willConnectTo _: UISceneSession, options _: UIScene.ConnectionOptions) {
    guard let window else { return }
    PrivacyScreen.enableSecurity(at: window)
}
```

#### 2.7.2 Protection of one screen

```swift
override func viewDidAppear(_ animated: Bool) {
    super.viewDidAppear(animated)
    PrivacyScreen.enableSecurity(at: self, configuration: .warning())
}

override func viewWillDisappear(_ animated: Bool) {
    super.viewWillDisappear(animated)
    PrivacyScreen.disableSecurity(at: self)
}
```

#### 2.7.3 Protection of one view

The remainder of the screen stays available for capture.

```swift
PrivacyScreen.enableSecurity(at: cardNumberLabel)
PrivacyScreen.disableSecurity(at: cardNumberLabel)
```

> **NOTE:** The library puts a secure field in the position of the view. The
> field keeps the size that the view had at the start of the protection. Thus a
> view that gets its size from its content does not change size while the
> protection is on.

#### 2.7.4 Full configuration

```swift
var configuration = PrivacyScreenConfiguration()
configuration.blocksScreenCapture = true
configuration.captureOverlay = .init(
    message: "Screen recording is not allowed.",
    image: UIImage(named: "warning"),
    blurStyle: .systemThickMaterial
)
configuration.onScreenshot = { Analytics.log("screenshot_taken") }
configuration.onCaptureStateChange = { isCapturing in print("capturing:", isCapturing) }

PrivacyScreen.enableSecurity(at: window, configuration: configuration)
```

#### 2.7.5 Function of each configuration item

| Item | Function |
|---|---|
| `blocksScreenCapture` | The screenshot, the screen recording and the app switcher image become empty. The library moves each protected view into a secure `UITextField` canvas. The system does not include this canvas in a capture. |
| `captureOverlay` | The library shows a blurred cover while `UIScreen.isCaptured` is true. This occurs during a screen recording, AirPlay mirror or QuickTime capture. The recording is already empty. The cover tells the user the cause. |
| `onScreenshot` | The library calls this closure for `userDidTakeScreenshotNotification`. The image is already empty. Use this closure to make a log entry or to show a warning. |

> **CAUTION: CALL ALL `PrivacyScreen` METHODS FROM THE MAIN THREAD.**

### 2.8 Localization

The package contains English and Vietnamese messages. To replace a message,
declare the same key in the `Localizable.strings` file of your app. The main
bundle has priority.

```
"MobileSecurity.alert.title" = "Cannot continue";
"MobileSecurity.violation.suspiciousApp" = "Remove the app that is not approved.";
```

These keys are available:

- `MobileSecurity.alert.title`
- `MobileSecurity.alert.exit`
- `MobileSecurity.capture.warning`
- `MobileSecurity.violation.<IntegrityViolationType.rawValue>`

---

## 3. Android

For the full procedures, refer to [`android/README.md`](android/README.md).
This is the minimum installation:

```kotlin
// settings.gradle.kts
dependencyResolutionManagement {
    repositories { maven("https://jitpack.io") }
}

// app/build.gradle.kts
dependencies {
    implementation("com.github.hartzedstory.MobileSecurity:mobilesecurity:1.0.0")
}
```

---

## 4. Repository layout

| Path | Content |
|---|---|
| `Package.swift` | The Swift package manifest |
| `Sources/MobileSecurity/` | The iOS source files, the localized messages and the DocC catalog |
| `Tests/MobileSecurityTests/` | The iOS unit tests |
| `android/` | The Kotlin library. JitPack makes the release. |

---

## 5. License

MIT. Refer to [LICENSE](LICENSE).
