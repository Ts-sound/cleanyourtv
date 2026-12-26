# CleanYourTV: FFALCON / TCL r34a0 Android 5.1.1 (API 22) Port

Independent, experimental source port for the **FFALCON (雷鸟) r34a0** TV running
Android 5.1.1 / API 22 (Amlogic, TCL firmware, 1920×1080). It follows the
API 23 Xiaomi approach from [CleanYourTV issue #958](https://github.com/Gathin23/cleanyourtv/issues/958)
and the `xmen-android6` branch of [yukunwu/cleanyourtv](https://github.com/yukunwu/cleanyourtv/tree/xmen-android6),
adapted further down to API 22 and to TCL's system components. Derived from
[CleanYourTV](https://github.com/Gathin23/cleanyourtv) version 2.6 under the MIT license.
This is not an upstream-supported release.

## Why a port is needed

- Upstream requires `minSdk 26`; the TV is API 22.
- TCL's firmware refuses any APK that declares `CATEGORY_HOME` with
  `INSTALL_PARSE_FAILED_INCONSISTENT_CERTIFICATES: disable install launcher app not signature by tcl`.
  Stock `com.tcl.cyberui` therefore stays enabled, and the port takes over Home
  via a delayed redirect (same strategy as issue #958).

## Compatibility changes

- Separate application ID `com.port.tvhome.r34a0`; Java namespace stays
  `com.gathin.tvhome`. Version `2.6-r34a0-api22` (versionCode 8).
- `minSdk 22`, `targetSdk 34`. Core-library desugaring (`desugar_jdk_libs:2.0.4`)
  backports `java.time`, functional interfaces and collection methods.
- `AndroidManifest.xml`: the `CATEGORY_HOME` intent-filter is removed (TCL
  signature gate); `LEANBACK_LAUNCHER` plus `LAUNCHER` remain so the app can be
  launched as an ordinary app.
- `res/values/styles.xml`: drops `android:drawableTint` (API 23 attribute).
- `MainActivity.java`:
  - `getSystemService(ConnectivityManager.class)` → `(ConnectivityManager) getSystemService(CONNECTIVITY_SERVICE)`.
  - `setCompoundDrawableTintList(null)` guarded with `Build.VERSION.SDK_INT >= 23`.
  - `openSettingsPanel()`: on API < 24, TCL settings are a service-hosted dialog.
    It starts `com.tcl.settings/com.tcl.settings.ShowWindowService` with
    `com.tcl.quickmenu.dismiss` (`Type=Walleve`) first to reset `SETTING_CAN_DISMISS`,
    then `com.tcl.settings.SHOW_WINDOW` (`Type=Settings`). Falls back to the
    standard Settings intent on other ROMs.
- `ServiceRepair.java`: `context.checkSelfPermission(...)` →
  `context.checkPermission(..., android.os.Process.myPid(), android.os.Process.myUid())`.
- `res/values/config.xml`:
  - `stock_home_redirect` = `com.tcl.cyberui`
  - `source_panel_service` = `com.tcl.sourcemananger/com.tcl.insrc.ShowWindowService`
    with action `com.tcl.insrc.SHOW_WINDOW` — opens the TV's native “信源选择”
    panel (电视 / HDMI1 / HDMI2 / AV / 蓝牙连接).
  - `settings_fallback_components` second entry = `com.tcl.settings/com.tcl.settings.MainActivity`
    (that activity only starts the settings service and finishes).
- Wallpaper software decode, system sans-serif fonts and buffered caption I/O
  are inherited from the `xmen-android6` port.

## Home takeover (same idea as issue #958)

- `HomeKeyService` (AccessibilityService) listens to
  `TYPE_WINDOW_STATE_CHANGED` and polls `UsageStats` once per second; after
  `com.tcl.cyberui/.MainActivity` has been in the foreground for about 6 seconds
  it brings `com.gathin.tvhome.MainActivity` back to the front.
- Requires the owner's explicit accessibility and usage-access grants; no
  INTERNET permission, root, or screen-content access is used.
- Stock Home (`com.tcl.cyberui`) is never disabled or uninstalled.
- Limitation: this is a **delayed takeover**, not an instant Home remap. Pressing
  Home or cold-booting shows the stock CyberUI desktop first for ~6 seconds.
  Reinstalling or force-stopping the port unbinds the helper and may clear the
  accessibility entry; re-check after maintenance.

## Install (ADB over the local network)

TCL only allows APK installation after its install configuration properties are set:

```sh
adb connect <tv-ip>:5555
adb shell setprop persist.tcl.debug.installapk 1
adb shell setprop persist.tcl.installapk.enable 1
adb install -r launcher/app/build/outputs/apk/release/app-release.apk
```

Then launch `com.port.tvhome.r34a0/com.gathin.tvhome.MainActivity` once and, only
after an explicit owner decision, enable the takeover helper:

```sh
adb shell appops set com.port.tvhome.r34a0 GET_USAGE_STATS allow
adb shell settings put secure enabled_accessibility_services com.port.tvhome.r34a0/com.gathin.tvhome.HomeKeyService
adb shell settings put secure accessibility_enabled 1
```

To undo, uninstall `com.port.tvhome.r34a0` and clear the accessibility entry.
`debloat/restore-port.ps1` does this on Windows for a TV at `192.168.1.14`.

## Optional de-bloat

TCL's firmware rejects `pm disable-user` with a `SecurityException`; `pm hide`
works. `debloat/debloat.txt` lists the 20 packages hidden on the target TV
(ads/analytics, preinstalled video/education/weather, voice assistant, updater).
Stock launcher, TCL settings, input-source manager, casting, app store, browser
and the user's third-party app stay visible. `debloat/restore-debloat.ps1`
reverses every entry with `pm unhide`.

A SEPARATE `/data/local/bootvideo/` cache (present on the test TV before de-bloat)
holds a downloaded 15-second boot ad (`bootvideo.ts` + `ts.ini`). TCL's
`/system/bin/bootanimation` and `/system/bin/bootplayer` play it while showing
“智能桌面启动中...” and “广告剩余/秒后可跳过广告”. Hiding packages does not remove
this file, so delete it once with `debloat/clear-boot-ad.ps1` (runs
`rm -rf /data/local/bootvideo`) to fall back to the stock TCL/FFALCON boot
animation. On the test TV the directory was created before de-bloat and did not
reappear after rebooting.

## Build

This isolated directory preserves the independently tested source project; the
original root `launcher/` and install scripts still belong to upstream.

Requirements: JDK 17, Android SDK platform 34, build-tools 34.0.0 and Python 3
for verification. Set `JAVA_HOME` and `ANDROID_HOME`, then run:

```sh
bash verify.sh
```

The Gradle wrapper is pinned to 8.9 and verifies its download checksum.
Release output: `launcher/app/build/outputs/apk/release/app-release.apk` (~692 KiB).
Do not publish a prebuilt binary as a substitute for reproducible source.

## On-device validation (2026-12-26, r34a0)

- `lintRelease testReleaseUnitTest assembleRelease`: all unit tests pass, API lint
  has zero errors; APK ~692 KiB.
- Install over ADB via the TCL install flags returns Success. App launches and
  renders the Apple-TV style home; D-pad navigation verified.
- **输入源** pill opens the native TCL source panel; **设置** pill opens the
  native TCL settings dialog; BACK returns to the port launcher.
- HOME key: stock CyberUI briefly, then the port returns after ~6 s.
- After a full reboot the port is already in the foreground once ADB is back and
  the accessibility entry persisted.
- Remaining limitations: stock boot animation/promo rows inside CyberUI are
  unchanged (system content), takeover is delayed, and this is not an
  officially supported modification. Themes (e.g. `aurora`), dock apps and
  greeting remain configurable in `res/values/config.xml`.

## License

Original work copyright (c) 2026 Gathin; see LICENSE. Modifications are
provided under the same MIT license. No APKs, secrets or device dumps belong
in version control.