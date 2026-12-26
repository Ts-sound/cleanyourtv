# TCL ak30a5（Android 9 / API 28）实践流程日志

日期：2026-12-26　设备：TCL ak30a5，`192.168.1.15:5555`
结论：基于上游 CleanYourTV 3.8 做一个 Android 9 独立端口（`com.port.tvhome.ak30a5`），禁用开机广告与预装臃肿包，保留 CyberUI 系统桌面不卸载，通过无障碍 `HomeKeyService` 监听窗口并将 Home 键重定向回端口桌面。TCL 固件不允许第三方桌面声明 `CATEGORY_HOME`，且按 Home 键时 AOSP `checkAppSwitchAllowedLocked()` 会拦截 5 秒内的后台 Activity 启动，因此端口将 Home 重定向延迟设为 5.5 秒：按 Home 后先短暂出现 CyberUI，随后自动回到端口桌面。

---

## 1. 仓库与分支

- 本地仓库：`D:\th\doubao\cleanyourTV`，上游 CleanYourTV 3.8。
- 用户仓库：`https://github.com/Ts-sound/cleanyourtv`。
- 本机远端名：`ts`（`https://github.com/Ts-sound/cleanyourtv.git`）。
- 端口分支：`tcl-ak30a5-android9`。
- 端口源码：`ports/tcl-ak30a5-android9/launcher/`（复制自上游 `launcher/`，根目录 `launcher/` 保持干净）。
- 构建产物：`work/port-ak30a5/tvhome-3.8-ak30a5.apk`（git 忽略）。

## 2. 设备信息

- 型号：TCL `ak30a5`，Android 9 / SDK 28，1920×1080，density 240。
- 指纹：`TCL/ak30a5/ak30a5:9/PPR1.180610.011/20240626:user/dev-keys`。
- 原默认桌面：`com.tcl.cyberui/com.tcl.cyberui.MainActivity`。
- 原 `boot_app_componentname=com.tcl.cyberui/.MainActivity`。
- 重启后 ADB 5555 会自动关闭，需在电视上重开（设置→本机信息→遥控器「上上下下左右」，或 信源→模拟接收→菜单→对比度→输入 1950）。

## 3. 备份与去臃肿

初始状态备份：`backup/ak30a5-2026-12-26/initial-state.txt`（getprop、pm list、settings 等；初始没有 disabled 包）。

通过 `pm disable-user --user 0` 禁用 21 个包（完整清单见 `ports/tcl-ak30a5-android9/debloat/debloat.txt`）：

- 开机广告/推送/统计：`com.tcl.bootadservice`、`com.tcl.bi`、`com.tcl.c2dm.client`、`com.tcl.tvhealthcheck`、`com.tcl.logkit`
- 语音/搜索/预装内容：`com.tcl.recognize.service`、`com.tcl.wholenetsearch`、`com.tcl.ffkaraoke`、`com.tcl.ffeducation`、`com.tcl.tclmusic`、`com.tcl.gamecenter`、`com.tcl.playskill`、`com.tcl.appreciate.art`、`com.tcl.common.weather`、`com.tcl.ttvs`、`com.iflytek.xiri2.hal`
- 语音框架：`com.tcl.walleve`、`com.tcl.walleve.aidaemon`
- 系统更新：`com.tcl.versionUpdateApp`、`com.snm.upgrade`
- 协议页：`com.tcl.useragreement`

保留用户选择的应用：浏览器、投屏、应用商店。

开机视频广告目录：备份 `work/port-ak30a5/bootvideo-backup.tar` 后，删除设备上的 `/data/local/bootvideo`、`/data/local/strbootvideo`；重启后未再生成。

## 4. 端口改动

基于 CleanYourTV 3.8，applicationId 改为 `com.port.tvhome.ak30a5`，主要修改：

- `AndroidManifest.xml`：删除 `MainActivity` 的 `CATEGORY_HOME` intent-filter（保留 `LEANBACK_LAUNCHER`），绕过 TCL 安装时的桌面签名门禁：
  `INSTALL_PARSE_FAILED_INCONSISTENT_CERTIFICATES: disable install launcher app not signature by tcl`。
- `HomeKeyService.java`：
  - `openHome()` 改为显式 `new Intent(this, MainActivity.class)` + `FLAG_ACTIVITY_NEW_TASK | FLAG_ACTIVITY_RESET_TASK_IF_NEEDED`，不携带 `CATEGORY_HOME`。
  - `STOCK_HOME_DELAY_MS` 由 150ms 改为 **5500ms**（Home 键路径，见第 6 节根因）；另设 `FAST_STOCK_HOME_DELAY_MS = 150ms`，开机首次绑定后由 `probeAtBoot()` 标记的开机窗口（30s）以及亮屏唤醒窗口（`ACTION_SCREEN_ON`，20s）内的 CyberUI 窗口都使用短延迟；若短延迟被 5 秒切换保护拦住，则 `stockHomeRetry` 在 5.5 秒后兜底重试一次。
  - `HomeKeyServiceTest` 中对应断言由 `< 500` 改为 `>= 5000`。
- `res/values/config.xml`：
  - `settings_fallback_components` 首位：`com.tcl.settings/com.tcl.settings.ui.MainActivity`。
  - `source_panel_service=com.tcl.settings/com.tcl.insrc.ShowWindowService`，`source_panel_action=com.tcl.insrc.SHOW_WINDOW`。
  - `stock_home_redirect=com.tcl.cyberui`。
  - `hidden_apps` 增加 `com.tcl.cyberui`。
- 无障碍服务：`com.port.tvhome.ak30a5/com.gathin.tvhome.HomeKeyService`（label 首页键，`canRequestFilterKeyEvents=true`，运行时申请 `TYPE_WINDOW_STATE_CHANGED`）。

## 5. 构建与安装

构建环境：

- JDK：`work/toolchain/jdk-17.0.21.1+2`
- SDK：`work/toolchain/sdk`
- Gradle：`work/toolchain/gradle-8.9/bin/gradle.bat`
- `GRADLE_USER_HOME=work/toolchain/gradle-home`

离线构建（临时将 `settings.gradle` 改为阿里云镜像、写 `local.properties`，构建后还原并清理 `build/.gradle`）：

```powershell
cd ports\tcl-ak30a5-android9\launcher
$env:JAVA_HOME='D:\th\doubao\cleanyourTV\work\toolchain\jdk-17.0.21.1+2'
$env:ANDROID_HOME='D:\th\doubao\cleanyourTV\work\toolchain\sdk'
$env:GRADLE_USER_HOME='D:\th\doubao\cleanyourTV\work\toolchain\gradle-home'
& 'D:\th\doubao\cleanyourTV\work\toolchain\gradle-8.9\bin\gradle.bat' --no-daemon --offline '-PlauncherApplicationId=com.port.tvhome.ak30a5' assembleRelease
```

安装（TV 为 `192.168.1.15`）：

1. `tools\venv\Scripts\python.exe -I tools\b64push.py work\port-ak30a5\tvhome-3.8-ak30a5.apk /data/local/tmp/tvhome-3.8-ak30a5.apk`
2. `pm install -r -d /data/local/tmp/tvhome-3.8-ak30a5.apk`
3. 启用无障碍：
   `settings put secure enabled_accessibility_services com.port.tvhome.ak30a5/com.gathin.tvhome.HomeKeyService`
   `settings put secure accessibility_enabled 1`
4. 首次安装如遇安装验证器失败，已设置并保留：
   `settings put global verifier_verify_adb_installs 0`
   `settings put global package_verifier_enable 0`

## 6. Home 键回 CyberUI 的根因与处理

现象：按 Home 键先回到 `com.tcl.cyberui/.MainActivity`，`HomeKeyService` 检测到后尝试启动端口 `MainActivity`，日志报：

```text
ActivityManager: START u0 {flg=0x10200000 cmp=com.port.tvhome.ak30a5/com.gathin.tvhome.MainActivity} from uid 10055
ActivityManager: Activity start request from 10055 stopped
```

排查结论：

- 该日志来自 AOSP Android 9 `ActivityManagerService.checkAppSwitchAllowedLocked()`（`APP_SWITCH_DELAY_TIME = 5*1000`）。按 Home 触发桌面切换时系统调用 `stopAppSwitches()` 设置 5 秒窗口，窗口内非 recents/无 `STOP_APP_SWITCHES` 权限的 uid（端口桌面为 10055）启动 Activity 会被拦截。
- 之前尝试过的 `appops`（APP_AUTO_START / APP_ASSOC_START / SYSTEM_ALERT_WINDOW / RUN_IN_BACKGROUND 等）、`deviceidle whitelist`、`app_auto_boot_auto_management` 都无效；TCL 电视卫士（`com.tcl.guard`）中「应用自动启动」里端口桌面（显示名「主屏幕」）本来已是「已开启」。
- 该固件上无障碍 `onKeyEvent` 收不到 `KEYCODE_HOME`（用 config.json 设 `home_long_press_home: true` 测试，按 Home 仍会先进入 CyberUI），因此无法直接吞掉 Home 键。
- 端口曾尝试通过反射调用隐藏接口 `IActivityManager.setAllowAppSwitches` 把自身 uid 加入白名单，但该方法实际在 `ActivityManagerInternal` 的 `LocalService`（系统进程内部）而非 `IActivityManager` binder 接口中，无法从应用调用。

处理：将 `HomeKeyService.STOCK_HOME_DELAY_MS` 调整为 **5500ms**，等 5 秒窗口结束后再启动端口 `MainActivity`。随后发现同一个延迟也作用于开机/唤醒重定向，表现为开机或亮屏先停在原桌面好几秒。进一步观察到开机流程是「新桌面 → 原桌面 → 几秒 → 新桌面」：

- 原因：第一版开机修复把 `bootRedirectUntil` 标记在第一次 CyberUI 窗口事件后立即清零；TCL 开机完成时又第二次拉起 CyberUI，于是第二次事件落回 5.5 秒长延迟；另外待机亮屏也会重启 CyberUI，此前没有亮屏短延迟窗口。
- 现改为 `fastHomeRedirectUntil` 窗口内持续生效：`probeAtBoot()` 首次开机绑定时设置 30s 窗口；`ACTION_SCREEN_ON` 亮屏时设置 20s 窗口；窗口内每次 CyberUI 窗口事件都用 `FAST_STOCK_HOME_DELAY_MS = 150ms`，不因一次事件消费标记。
- 同时增加兜底：短延迟发起后若被 5 秒应用切换保护拦截，`stockHomeRetry` 在 5.5 秒后检查端口桌面是否在前台，必要时再执行一次重定向。
- 用户正常按 Home 键（不在开机/亮屏窗口内）仍使用 `STOCK_HOME_DELAY_MS = 5500ms`。

验证结果（新 APK 已重新安装）：

- 按 Home 后约 5.5 秒自动回到端口桌面；
- 日志只出现 `START u0 ... from uid 10055`，不再出现 `Activity start request from 10055 stopped`；
- 证据截图：`shots/65-ak30a5-home-redirect.png`（以及此前的 `shots/54-ak30a5-after-reboot.png`、`shots/55-ak30a5-home-ok.png` 等）。

限制：按 Home 键后会先显示 CyberUI（约 5.5 秒），然后自动弹回端口桌面（系统 5 秒应用切换保护所致）。

### 6.1 开机/待机唤醒仍停原桌面数秒的最终修复

后续排查：多次查看 `uptime` 连续（未真正冷重启），且 `mWakefulness=Awake`，确认用户所谓“关机/开机”是 TCL 遥控器待机/亮屏，Android 未重启；TCL 既不走开机 `probeAtBoot()`，也不一定发送 `ACTION_SCREEN_ON`，因此 `fastHomeRedirectUntil` 窗口未生效，CyberUI 仍走 5.5 秒长延迟。

最终改为不依赖任何开机/亮屏触发条件：**每次检测到 CyberUI 原桌面都先按 150ms 短延迟尝试返回端口桌面；若这次尝试被 AOSP 5 秒应用切换保护拦截，`stockHomeRetry` 在 5.5 秒后自动重试一次兜底。**

- 固件开机、待机亮屏或自行拉起 CyberUI（无 Home 键的应用切换保护）：约 150ms 内直接回端口桌面；
- 用户按 Home 键：前 3 次短延迟尝试被系统拦截（日志 `Activity start request from 10055 stopped`，不显示、无副作用），5.5 秒后 `stockHomeRetry` 成功返回端口桌面，体验与之前一致；
- 删除了 `fastHomeRedirectUntil`、`ACTION_SCREEN_ON` 临时窗口及其注销逻辑。

验证（APK 636873B，2026-12-26 20:12）：

- 模拟固件直接拉起原桌面：`am start -n com.tcl.cyberui/com.tcl.cyberui.MainActivity` → 日志 20:12:40.601 启动 CyberUI，20:12:40.903 端口桌面 `START ... from uid 10055`（约 300ms 成功），1.2 秒后焦点已在端口桌面；
- 按 Home 键复测：约 1 秒时前台仍为 CyberUI，约 6 秒时前台已回到端口 `MainActivity`，行为正常。

## 7. 其他已做设置

- `cmd deviceidle whitelist +com.port.tvhome.ak30a5`
- appops 已设 allow：`SYSTEM_ALERT_WINDOW`、`RUN_IN_BACKGROUND`、`RUN_ANY_IN_BACKGROUND`、`APP_AUTO_START`、`APP_ASSOC_START`
- 设备重启后端口桌面无障碍服务可正常重绑，首屏进入端口桌面（见 `shots/54-ak30a5-after-reboot.png`）。
- 注意：强制停止（`am force-stop`）端口应用会解除无障碍绑定，TCL 上需重新写入 `enabled_accessibility_services` 并 `accessibility_enabled=1`。

## 8. 主要证据与产物

- `shots/`：`50-ak30a5-before.png`、`51-ak30a5-launcher.png`、`52-ak30a5-after-home.png`、`53-ak30a5-home-test.png`、`54-ak30a5-after-reboot.png`、`55-ak30a5-home-ok.png`、`56-tguard-main.png`、`57-tguard-ui.png`、`58-tguard-home.png`、`59-tguard-menu.png`、`60-tguard-perm.png`、`61-tguard-autostart.png`、`62-tguard-assoc.png`、`63-tguard-mainmenu2.png`、`64-tguard-appmgr.png`、`65-ak30a5-home-redirect.png`。
- `work/port-ak30a5/tvhome-3.8-ak30a5.apk`：最终安装的端口 APK。
- `work/port-ak30a5/bootvideo-backup.tar`：开机广告目录备份。
- `work/ak30a5-buildbak/`：构建临时还原文件。