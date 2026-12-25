# MobileSecurity for Android

Device integrity checks and screen capture protection. This library has the same
set of commands as the [iOS Swift package](../README.md).

| Item | Data |
|---|---|
| Issue | 1.0.0 |
| Language | Simplified Technical English (ASD-STE100) |
| minSdk | 24 |
| compileSdk | 36 |
| Bytecode | Java 17 |

---

## 1. General

### 1.1 Properties

- The library does not use `QUERY_ALL_PACKAGES`.
- The library does not run shell commands.
- The library does not ask for a run time permission.
- No check writes data to the disk.

### 1.2 Limits of the checks

> **WARNING: DO NOT USE THIS LIBRARY AS THE ONLY SECURITY CONTROL.**
> The Magisk DenyList, Shamiko and the Zygisk modules can hide from all the checks
> in this library. For a result that the server can use, also use the
> [Play Integrity API](https://developer.android.com/google/play/integrity).

---

## 2. Installation

### 2.1 JitPack with the Kotlin DSL

1. Add the JitPack repository to `settings.gradle.kts`:

```kotlin
dependencyResolutionManagement {
    repositories {
        google()
        mavenCentral()
        maven("https://jitpack.io")
    }
}
```

2. Add the library to `app/build.gradle.kts`:

```kotlin
dependencies {
    implementation("com.github.hartzedstory.MobileSecurity:mobilesecurity:1.0.0")
}
```

> **NOTE:** The group id is `com.github.<user>.<repo>`. The artifact id is the name
> of the module. This is the JitPack format for one module of a multi-module build.
> In the place of `1.0.0`, you can use a git tag, a branch (`main-SNAPSHOT`) or a
> commit hash.

### 2.2 JitPack with the Groovy DSL

```groovy
// settings.gradle
dependencyResolutionManagement {
    repositories {
        google()
        mavenCentral()
        maven { url 'https://jitpack.io' }
    }
}

// app/build.gradle
dependencies {
    implementation 'com.github.hartzedstory.MobileSecurity:mobilesecurity:1.0.0'
}
```

---

## 3. Integrity check

Do these steps:

1. Set the configuration one time in `Application.onCreate`.
2. Examine the result before you show the first screen.

```kotlin
import com.ducna.mobilesecurity.MobileSecurity
import com.ducna.mobilesecurity.PrivacyApplication
import com.ducna.mobilesecurity.integrity.IntegrityCheck

// Step 1. Set the configuration.
class App : Application() {
    override fun onCreate() {
        super.onCreate()
        MobileSecurity.configuration = MobileSecurity.configuration.copy(
            checks = if (BuildConfig.DEBUG) IntegrityCheck.DEVICE else IntegrityCheck.ALL,
            onViolation = { analytics.log("integrity_violation", it.name) }
        )
    }
}

// Step 2. Examine the result.
class MainActivity : AppCompatActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        val result = PrivacyApplication.validateSecurity(this)
        if (!result.isSecure) {
            showBlockedScreen(result.violationType!!.message(this))
            return
        }
        setContentView(R.layout.activity_main)
    }
}
```

`validateSecurity` stops at the first check that fails. To find all the faults,
use `audit`:

```kotlin
val report = PrivacyApplication.audit(context)
Log.d("integrity", "${report.isSecure} ${report.violations.map { it.name }}")
```

> **CAUTION: `validateSecurity` AND `audit` READ THE FILE SYSTEM.**
> If the start time is critical, call these two functions on a background thread.
> The library always sends the policy actions back to the main thread.

```kotlin
lifecycleScope.launch {
    val result = withContext(Dispatchers.IO) { PrivacyApplication.audit(applicationContext) }
    if (!result.isSecure) showBlockedScreen()
}
```

### 3.1 Available checks

| `IntegrityCheck` | The library finds |
|---|---|
| `EMULATOR` | An emulator build fingerprint, `goldfish` or `ranchu` hardware, or a qemu device file |
| `ROOT_BINARIES` | `su`, `magisk` or `busybox` on the disk or on `PATH` |
| `SUSPICIOUS_APPS` | Magisk, KernelSU, APatch, SuperSU, LSPosed, Lucky Patcher or HttpCanary |
| `SUSPICIOUS_SYSTEM_PATHS` | `/data/adb/magisk`, `/data/adb/ksu`, an Xposed jar or `Superuser.apk` |
| `WRITABLE_SYSTEM_PATHS` | `/system`, `/vendor` or `/product` mounted again as `rw`. The library reads `/proc/self/mounts`. |
| `TEST_KEYS` | The text `test-keys` in `Build.TAGS` |
| `DANGEROUS_PROPERTIES` | `ro.debuggable=1`, `ro.secure=0` or `service.adb.root=1` |
| `INJECTED_LIBRARIES` | Frida, Substrate, Xposed, Riru or Zygisk in `/proc/self/maps` |
| `DEBUGGER` | An attached debugger, or the `FLAG_DEBUGGABLE` flag in the app |
| `SIDELOADED` | An installer package that is not a trusted store |
| `SELINUX_PERMISSIVE` | SELinux in the permissive mode, or SELinux off |

Two sets are available: `IntegrityCheck.ALL` and `IntegrityCheck.DEVICE`. The
`DEVICE` set contains all the checks except `EMULATOR`. To make a different set,
use set operations:

```kotlin
checks = IntegrityCheck.ALL - IntegrityCheck.DEBUGGER - IntegrityCheck.SIDELOADED
```

> **NOTE: DISTRIBUTION OUTSIDE GOOGLE PLAY.**
> The `SIDELOADED` check compares the recorded installer with
> `MobileSecurityConfiguration.trustedInstallers`. The default value is Google Play
> only. Add your store, or remove the check.
>
> ```kotlin
> trustedInstallers = setOf("com.android.vending", "com.amazon.venezia")
> ```

> **NOTE: PACKAGE VISIBILITY FOR `SUSPICIOUS_APPS`.**
> Android 11 and later hide the other packages. Thus the library declares a
> `<queries>` block. This block names only the packages that the library examines.
> Gradle merges the block into your app automatically. You do not need
> `QUERY_ALL_PACKAGES`. You do not need a Play policy declaration.

### 3.2 Violation policy

`MobileSecurityConfiguration.violationPolicy` selects the action after a fault.

| Policy | Action |
|---|---|
| `ViolationPolicy.Report` (default) | The library calls `onViolation` and returns. |
| `ViolationPolicy.Alert` | The library shows a dialog. The app closes when the user closes the dialog. This policy needs an `Activity` context. With a different context, the library uses the `Report` policy. |
| `ViolationPolicy.Terminate` | The library calls `finishAffinity()`. Then the library stops the process. |

```kotlin
MobileSecurity.configuration = MobileSecurity.configuration.copy(
    violationPolicy = ViolationPolicy.Alert,
    alert = AlertConfiguration(
        title = "Cannot continue",
        exitActionTitle = "Close",
        terminatesOnDismiss = true
    )
)
```

---

## 4. Privacy screen

`FLAG_SECURE` does these functions:

- It makes the screenshot fail.
- It makes the screen recording and the screen share empty.
- It keeps the window out of the recents image.

### 4.1 Procedures

```kotlin
// One screen
override fun onCreate(savedInstanceState: Bundle?) {
    super.onCreate(savedInstanceState)
    PrivacyScreen.enableSecurity(this)
}

// All the screens, for the full life of the process
class App : Application() {
    override fun onCreate() {
        super.onCreate()
        PrivacyScreen.enableSecurityForAllActivities(this)
    }
}

// A dialog. Its window does not get the flag from the activity.
PrivacyScreen.enableSecurity(bottomSheetDialog)
```

> **CAUTION: CALL ALL `PrivacyScreen` METHODS FROM THE MAIN THREAD.**

### 4.2 Screenshot callback (API 34 and later)

The library does not declare `DETECT_SCREEN_CAPTURE`. Gradle would merge the
permission into each app, and most apps do not use the callback. To get the
callback, declare the permission in your app:

```xml
<!-- app/src/main/AndroidManifest.xml -->
<uses-permission android:name="android.permission.DETECT_SCREEN_CAPTURE" />
```

This permission has the `normal` protection level. Android gives it at the
installation. There is no run time dialog. If the permission is not available, the
library does not install the callback. The library does not cause an exception.

```kotlin
PrivacyScreen.enableSecurity(
    activity = this,
    configuration = PrivacyScreenConfiguration(
        blocksScreenCapture = true,
        onScreenshot = { analytics.log("screenshot_attempt") }
    )
)
```

### 4.3 Platform limits

| Function | Behavior |
|---|---|
| Screenshot and recording block | Available on all supported API levels. The library uses `FLAG_SECURE`. |
| Recents image hidden | `FLAG_SECURE` does this function. Use `hidesInRecents` if you do not block the capture (API 33 and later). |
| `onScreenshot` callback | Available on API 34 and later only. Declare `DETECT_SCREEN_CAPTURE` in your manifest. Android gives no screenshot signal before API 34. Thus the library cannot call the closure on an older release. |
| Screen recording state | Not available. Android has no equivalent of `UIScreen.isCaptured`. Thus Android has no equivalent of the iOS blur cover. |
| Protection of one view | Not possible. `FLAG_SECURE` applies to the full window. Put the sensitive content in its own activity or dialog. |

---

## 5. Localization

The library contains English and Vietnamese messages. To replace a message,
declare the same resource name in your app. The app resources have priority over
the library resources.

```xml
<!-- app/src/main/res/values/strings.xml -->
<string name="mobilesecurity_alert_title">Cannot continue</string>
<string name="mobilesecurity_violation_root_binaries">Disable the root access.</string>
```

These resource names are available:

- `mobilesecurity_alert_title`
- `mobilesecurity_alert_exit`
- `mobilesecurity_capture_warning`
- `mobilesecurity_violation_<violation name in snake case>`

---

## 6. Local build

```bash
cd android
echo "sdk.dir=$HOME/Library/Android/sdk" > local.properties   # or set ANDROID_HOME
./gradlew :mobilesecurity:assembleRelease
./gradlew :mobilesecurity:testDebugUnitTest
./gradlew :mobilesecurity:publishToMavenLocal -PGROUP=com.github.hartzedstory.MobileSecurity
```

---

## 7. Release procedure

1. Change `VERSION_NAME` in `android/gradle.properties`.
2. Change `VERSION` in `MobileSecurity.kt`.
3. Change `MobileSecurity.version` in the iOS sources.
4. Commit the changes. Then make the tag and send it to the remote:
   ```bash
   git tag 1.0.1 && git push origin main --tags
   ```
5. Open `https://jitpack.io/#hartzedstory/MobileSecurity`.
6. Click **Get it** for the new tag. JitPack runs
   [`jitpack.yml`](../jitpack.yml) from the root of the repository. This file goes
   into the `android/` directory. Then it runs `publishToMavenLocal` with the tag
   as the version. The first build needs some minutes. JitPack keeps the result in
   a cache for the subsequent builds.
7. If the build fails, read the log at
   `https://jitpack.io/com/github/hartzedstory/MobileSecurity/<tag>/build.log`.
