# CleanYourTV: TCL ak30a5 Android 9 (API 28) Port

Independent experimental source port of CleanYourTV 3.8 for the **TCL ak30a5**
TV running Android 9 / API 28 (1920×1080, density 240). Derived from
[CleanYourTV](https://github.com/Gathin23/cleanyourtv) under the MIT license.
This is not an upstream-supported release.

## Why a port is needed

- TCL's firmware rejects any APK declaring `CATEGORY_HOME` from a non-TCL
  signature (`INSTALL_PARSE_FAILED_INCONSISTENT_CERTIFICATES: disable install
  launcher app not signature by tcl`). Stock `com.tcl.cyberui` stays enabled.
- The port therefore removes `CATEGORY_HOME` and takes over Home through the
  accessibility helper `HomeKeyService`.
- On this firmware, pressing Home first opens CyberUI and AOSP
  `ActivityManagerService.checkAppSwitchAllowedLocked()` rejects an app's
  Activity start for 5 seconds (`Activity start request from 10055 stopped`).
  The helper waits 5.5 seconds before redirecting back to this launcher.

## Port changes

- Application ID: `com.port.tvhome.ak30a5`; Java package remains
  `com.gathin.tvhome`; version 3.8.
- `AndroidManifest.xml`: removed the `CATEGORY_HOME` intent-filter from
  `MainActivity` (TCL signature gate), kept `LEANBACK_LAUNCHER`.
- `HomeKeyService.java`:
  - `openHome()` starts `MainActivity` explicitly without `CATEGORY_HOME`.
  - `STOCK_HOME_DELAY_MS = 5500L` waits past the 5 s app-switch block for
    Home-key switches.
  - `FAST_STOCK_HOME_DELAY_MS = 150L` is used for stock-home revivals during
    the boot window (`probeAtBoot()`, 30 s) and screen-on wake window
    (`ACTION_SCREEN_ON`, 20 s); the fast flag is not consumed after one event,
    because TCL relaunches CyberUI more than once at boot/wake. If a fast
    attempt is blocked by the 5 s app-switch guard, `stockHomeRetry` retries
    once after 5.5 s as a fallback.
- `res/values/config.xml`:
  - `stock_home_redirect = com.tcl.cyberui`
  - `hidden_apps` includes `com.tcl.cyberui`
  - `settings_fallback_components` starts with
    `com.tcl.settings/com.tcl.settings.ui.MainActivity`
  - `source_panel_service = com.tcl.settings/com.tcl.insrc.ShowWindowService`
    and `source_panel_action = com.tcl.insrc.SHOW_WINDOW`

## Build

The port is built offline with JDK 17, Android SDK and Gradle 8.9 (paths in
the local workspace are `work/toolchain/...`; adjust to your own toolchain):

```powershell
cd ports\tcl-ak30a5-android9\launcher
# point local.properties at your Android SDK
$env:JAVA_HOME='<jdk-17>'
$env:ANDROID_HOME='<android-sdk>'
$env:GRADLE_USER_HOME='<gradle-home>'
& '<gradle-8.9>\bin\gradle.bat' --no-daemon --offline `
  '-PlauncherApplicationId=com.port.tvhome.ak30a5' assembleRelease
```

The APK is at `app/build/outputs/apk/release/app-release.apk`.

## Install and verify

```text
adb connect 192.168.1.15:5555
adb push app-release.apk /data/local/tmp/tvhome-3.8-ak30a5.apk
adb shell pm install -r -d /data/local/tmp/tvhome-3.8-ak30a5.apk
adb shell settings put secure enabled_accessibility_services com.port.tvhome.ak30a5/com.gathin.tvhome.HomeKeyService
adb shell settings put secure accessibility_enabled 1
```

- After pressing Home, CyberUI shows for about 5.5 seconds and then the port
  launcher comes back automatically.
- Debloat list and restore scripts are in `debloat/`.
- Detailed field notes: `logs/ak30a5-practice-log.md`.