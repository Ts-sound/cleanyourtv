# FFALCON / TCL r34a0（Android 5.1.1 / API 22）实践流程日志

日期：2026-12-26　设备：FFALCON（雷鸟）r34a0，`192.168.1.14:5555`
结论：参考 CleanYourTV issue #958 的 Xiaomi Android 6 兼容思路，完成了 r34a0 的 API 22 独立移植端口（`com.port.tvhome.r34a0`），实现 Apple TV 风格桌面 + 无障碍/UsageStats 延迟接管 + 原生“输入源/设置”入口，并整理了可逆的去臃肿方案。

---

## 1. 仓库获取

- 原始请求：`git clone https://github.com/Gathin23/cleanyourtv.git` 到本地 `D:\th\doubao\cleanyourTV`。
- 直连 GitHub 多次断流（RPC failed / schannel），本机 Git 不在 PATH（`D:\Program Files\Git\cmd\git.exe`）。
- 尝试本机代理 `127.0.0.1:7890` 仍不稳，最终经 `gh-proxy.com` 浅克隆成功：`git clone --depth 1 https://gh-proxy.com/https://github.com/Gathin23/cleanyourtv.git`（上游 commit `3fec8ad`）。
- 后将本项目推送到自己的仓库 `https://github.com/Ts-sound/cleanyourtv`，分支 `ffalcon-r34a0-api22`。

## 2. 环境与设备探测

- Python 虚拟环境：`tools/venv`（Python 3.13），安装 `adb-shell`、`rsa`、`cryptography`、`imageio-ffmpeg`；设备工具为 `tools/tv.py`（`TV_HOST=192.168.1.14`，支持 `--screenshot/--reboot/--push/--pull/"cmd"`）与 `tools/b64push.py`（Android 5 的 adbd 有 4 KB 限制，大文件需 base64 分块推）、`tools/adb-closed.py`。
- 设备信息：`AOSP on r34a0`，Android 5.1.1 / SDK 22，Amlogic，1920×1080 / density 240，`ro.adb.secure` 为空（ADB 5555 直接可连），`userdebug` + `dev-keys`，73 个初始包，无 leanback feature。
- 固件限制（与仓库 `examples/ffalcon-r34a0-cn` 记录一致）：
  - `pm disable-user` 被 TCL `SecurityException` 拒绝 → 改用 `pm hide` 隐藏包。
  - 任何声明 `CATEGORY_HOME` 的 APK 安装报 `INSTALL_PARSE_FAILED_INCONSISTENT_CERTIFICATES: disable install launcher app not signature by tcl` → 第三方桌面不能直接成为 HOME。
  - 解锁 ADB 安装：`setprop persist.tcl.debug.installapk 1` + `setprop persist.tcl.installapk.enable 1`。
- 初始状态备份保存到本机 `backup/r34a0-2026-12-26/initial-state.txt`（getprop、pm list、settings、ps 等），`after-reboot.txt` 用于重启后对比。
- 与用户确认：仅做去臃肿 + 后续按 #958 思路适配；禁用语音助手与系统更新；保留投屏（`com.sf.icasttv`）、应用商店（`com.tcl.appmarket2`）、浏览器（`com.tcl.browser`）。

## 3. 去臃肿（pm hide，20 个包）

清单写入 `debloat/debloat.txt`（本地原件 `work/r34a0-debloat.txt`），分 4 批逐条 `pm hide` 并逐批截图，重启后确认隐藏保持、可见包 53 个，回到原桌面 `com.tcl.cyberui/.MainActivity`：

| 分类 | 包名 |
|---|---|
| 广告/统计（7） | bootadservice、c2dm.client、messagebox、bi、usagestats、tvhealthcheck、xian.StartandroidService |
| 内容/预装（6） | vod、waterfall.resource、ffeducation、wholenetsearch、common.weather、tvweishi |
| 语音助手（5） | iflytek.xiri、xiri.recorder.svc、xiri2.hal、xiri2.system、walleve |
| 系统更新（2） | versionUpdateApp、snm.upgrade |

- 恢复脚本：`debloat/restore-debloat.ps1` 逐条 `pm unhide`（本固件 `pm enable` 不能撤销 hide）。
- 关闭 ADB 验证：`settings put global adb_enabled 0` 后 5555 拒绝连接（后续排查又重新开启）。

## 4. “开机仍有广告”排查

- 复查 20 个包仍为 hidden；受控重启跟踪发现屏幕先出现 `TCL 正在进行初始化...`（来自 `/system/media/adbootanimation.zip` 的一张 TCL logo 图，已拉出到本地 `work/adboot_frame.png`），之后一直是 CyberUI 原桌面；无 bootadservice / vod 屏保进程。
- 拉取 `/system/etc/bootvideo`（17 MB mp4，约 5.2 s，通用 Amlogic 开机视频，非广告）。
- 结论：剩余“广告”是 CyberUI 自带首页的促销条/VIP 推荐/“我的”页订购信息；原“视频屏保”来自 `com.tcl.vod` 的 `ScreenSaverVideoActivity`，随包隐藏后消失。未改固件，系统自带的开机动画与 CyberUI 内置推广行仍然存在。

## 5. 参考 issue #958 的桌面替换方案

- 此前结论“本机不能换第三方桌面”仅对“声明 HOME 的标准 APK”成立；issue #958 给出了另一条路：
  - `https://github.com/Gathin23/cleanyourtv/issues/958` → yukunwu 的 `xmen-android6` 分支（快照提交 `071a31ee…`，源自上游 `56cd3e81…`，MIT 许可），Xiaomi MiTV4-ANSM0 / API 23。
  - 要点：独立 `applicationId`；`ports/<机型>/` 独立工程；`coreLibraryDesugaring`（`desugar_jdk_libs:2.0.4`）；无 `INTERNET` 权限；不声明 HOME，改由 `HomeKeyService`（AccessibilityService，监听 `TYPE_WINDOW_STATE_CHANGED` + 每秒 `UsageStats` 轮询）在检测到原桌面活动 6 秒后 `startActivity` 拉起自制桌面；原桌面保持启用、不卸载。
- 实施：经 `gh-proxy` 克隆 `yukunwu/cleanyourtv` 的 `xmen-android6` 到 `work/fork-xmen-android6`，复制 `ports/xmen-android6` → `work/port-r34a0`。

## 6. API 22 移植改动

| 文件/位置 | 改动 |
|---|---|
| `launcher/app/build.gradle` | `applicationId 'com.port.tvhome.r34a0'`，`minSdk 22`，`versionCode 8`，`versionName '2.6-r34a0-api22'`；保留 desugaring 与 release 签名配置 |
| `AndroidManifest.xml` | 删除含 `CATEGORY_HOME` 的 intent-filter（绕过 TCL 签名闸门）；`LEANBACK_LAUNCHER` 增加 `LAUNCHER`，可作普通应用启动 |
| `res/values/port.xml` | 应用名 `TV 桌面（r34a0）` |
| `res/values/styles.xml` | 去掉 `android:drawableTint`（API 23 属性） |
| `MainActivity.java` | `getSystemService(ConnectivityManager.class)` → `(ConnectivityManager) getSystemService(CONNECTIVITY_SERVICE)`；`setCompoundDrawableTintList(null)` 加 `SDK_INT >= 23` 保护；新增 `openSettingsPanel()`（见第 9 节） |
| `ServiceRepair.java` | `checkSelfPermission` → `checkPermission(..., myPid(), myUid())` |
| `res/values/config.xml` | `stock_home_redirect=com.tcl.cyberui`；`settings_fallback_components` 第二项改为 `com.tcl.settings/com.tcl.settings.MainActivity`；`source_panel_service`/`source_panel_action` 见第 8 节 |
| `verify.sh` | 断言包名 `com.port.tvhome.r34a0`、`minSdkVersion 22` 等 |

构建工具链（本机 `work/toolchain/`，不入库）：
- 微软 OpenJDK 17（`aka.ms/download-jdk`，curl 需 `--ssl-no-revoke`）；
- Android cmdline-tools + `platforms;android-34`、`build-tools;34.0.0`、`platform-tools`；
- Gradle 8.9（wrapper 临时指向本地 zip，`GRADLE_USER_HOME=work/toolchain/gradle-home`；`settings.gradle` 临时用阿里云镜像）。
- 提交到仓库前已把 wrapper 地址与仓库配置还原为标准值。

构建与验证：
- `gradlew --no-daemon lintRelease assembleRelease` 成功，lint NewApi/InlinedApi 0 错误；release APK 约 692 KiB（`work/port-r34a0/launcher/app/build/outputs/apk/release/app-release.apk`）。
- `testReleaseUnitTest` 全部通过（BannerShape/CardFeature/Cards/DeviceEntries/DockOpacity/DockSlots/Festival/GlowStyle/GridNavigation/HomeForeground/HomeRedirectPolicy/LibraryApps 等测试类 0 失败）。

## 7. 安装与延迟接管验证

1. 设备已设 `persist.tcl.debug.installapk=1`、`persist.tcl.installapk.enable=1`。
2. `tools/b64push.py app-release.apk /sdcard/tvhome-r34a0*.apk`（md5 校验一致）→ `pm install -r` 返回 `install apk has be enabled from pm by user! Success`。
3. `am start -n com.port.tvhome.r34a0/com.gathin.tvhome.MainActivity`：Apple TV 风格首页正常渲染（顶栏：输入源 / WiFi / 应用网格 / 设置；大标题 + 环境光；dock 4 格：全景浏览器、媒体中心、应用商店、影视仓，下滚有应用网格）。D-pad 注入导航正常。
4. 接管开启：
   - `appops set com.port.tvhome.r34a0 GET_USAGE_STATS allow`（5.1 的 `appops get` 因权限报错但 set 生效）；
   - `settings put secure enabled_accessibility_services com.port.tvhome.r34a0/com.gathin.tvhome.HomeKeyService`；
   - `settings put secure accessibility_enabled 1`。
5. 验证：注入 HOME 键 → 约 2 秒时在 `com.tcl.cyberui/.MainActivity`，约 9.5 秒回到端口桌面（6 秒延迟接管生效）；`dumpsys accessibility` 显示服务已绑定。
6. 重启验证：重启后 ADB 恢复时端口桌面已在前台，无障碍设置保持。

## 8. 顶部“输入源”按钮修复

- 现象：顶栏“输入源”聚焦后按确认无反应（截图 `shots/15-topbar.png` 与 `16-inputs.png` 字节相同）。
- 原因：`config.xml` 仍沿用小米的 `com.xiaomi.mitv.settings/.SettingsBroadcastReceiver` / `INPUTSOURCE_POPUP`，本机无此组件。
- 排查：
  - `dumpsys package com.tcl.settings` 有 `com.tcl.settings/.ShowWindowService`（action `com.tcl.settings.SHOW_WINDOW` / `com.tcl.quickmenu.dismiss`）——实测对本机信源面板无效；
  - 发现 `KEYCODE_TV_INPUT`（178）由系统直接唤起 `com.tcl.sourcemananger` 的信源选择窗口；
  - `dumpsys package com.tcl.sourcemananger` 找到真正入口：service `com.tcl.sourcemananger/com.tcl.insrc.ShowWindowService`，action `com.tcl.insrc.SHOW_WINDOW`。用 `am startservice` 实测弹出原生“信源选择”面板（电视/HDMI1/HDMI2/AV/蓝牙连接）。
- 修改：`config.xml` 两项改为上述组件与 action；`openSourcePanel()` 走 `startService`（`resolveActivity`/广播接收器均不匹配时自动落到 `startService`）。重构建→重装→按确认键实测弹出 TCL 信源选择面板（截图 `shots/22-inputs-pill-ok.png`）。

## 9. 顶部“设置”按钮修复

- 现象：按确认无反应，焦点退回 dock。
- 排查过程：
  1. `am start -a android.settings.SETTINGS` 无法解析；本机无 `com.android.settings`。
  2. 直接启动 `com.tcl.settings/.MainActivity`（含 MAIN/LAUNCHER）瞬间 finish（`mLastPausedActivity … t130 f`）。
  3. 拉取并反汇编 `/system/app/SystemSettings/SystemSettings.apk`（`work/SystemSettings.apk`，aapt2 + dexdump）：`MainActivity.onCreate` 仅调用 `check()` 后 `finish()`；`check()` 对 MAIN/空 action 走 `startMain()`，启动 `com.tcl.settings/.ShowWindowService`，extras `Type=Settings`、`ITEM=...`。
  4. 实测首次 `am startservice … SHOW_WINDOW --es Type Settings` 无窗口。继续读 `ShowWindowService.onStartCommand` 字节码：入口检查静态标志 `SETTING_CAN_DISMISS`，`<clinit>` 初值为 `true` 时直接 return；只有收到 `ACTION_QUICKMENU`（`"com.tcl.quickmenu.dismiss"`）且 `Type` 为 Settings/Walleve/AIBox 时调用 `finishSettings()` 把它置回 `false`（`SETTING_WALLEVE_EXIT` 同理）。另外 `MainDialog` 需由 `ShowWindowService.startSettingDialog()` 创建。
  5. 验证序列：`am startservice -a com.tcl.quickmenu.dismiss -n com.tcl.settings/.ShowWindowService --es Type Walleve`，约 1 秒后再 `am startservice -a com.tcl.settings.SHOW_WINDOW … --es Type Settings` → `dumpsys window` 出现 `Window … com.tcl.settings` 且获得焦点；截图 `shots/35-settings-reset.png` 显示完整原生 TCL 设置页（网络/蓝牙与外设/图像/声音/通用/系统）。
- 实现：`MainActivity.btnSettings` 点击改走 `openSettingsPanel()`（API < 24 时先发 dismiss 再 `postDelayed 700ms` 发 SHOW_WINDOW；其他情况回退标准 Settings intent）。
- 验证：桌面顶栏移到“设置”按确认 → 弹出 TCL 设置页（截图 `shots/36-settings-pill-ok.png`）；BACK 关闭回到端口桌面；再按 HOME 仍 6 秒接管回端口桌面。

## 10. 重装后的注意事项与最终回归

- 覆盖重装/`pm force-stop` 会解绑无障碍服务，`settings get secure enabled_accessibility_services` 变为空；需要重新执行一次：
  - `settings put secure enabled_accessibility_services com.port.tvhome.r34a0/com.gathin.tvhome.HomeKeyService`
  - `settings put secure accessibility_enabled 1`
- 重设后再次完整重启（`tools/tv.py --reboot`，等待约 70 秒）：ADB 恢复后 `mCurrentFocus` 即为 `com.port.tvhome.r34a0/com.gathin.tvhome.MainActivity`，无障碍条目保持，端口桌面正常渲染（截图 `shots/38-final-reboot.png`）。

## 11. 仓库整理与交付

- 新建分支 `ffalcon-r34a0-api22`（基于 `main` `3fec8ad`），把端口工程放到 `ports/ffalcon-r34a0-api22/`（`launcher/` 源码、`README.md`、`AGENTS.md`、`verify.sh`、`debloat/` 清单与两个 PowerShell 还原脚本）；排除 `.gradle/`、`app/build/`、APK、`local.properties`；wrapper 与 maven 仓库恢复标准配置；`work/`、`shots/`、`backup/` 由根 `.gitignore` 忽略，不入库。
- 提交 `b2c643f` 已推送到 `https://github.com/Ts-sound/cleanyourtv` 的 `ffalcon-r34a0-api22` 分支（本地新增远端名 `ts`）。
- 本机保留的证据（未入库）：`work/`（构建日志 `lint22.log`、`build22*.log`、`test22.log`，反汇编 `SystemSettings_dex/`，工具链 `toolchain/`，端口工程 `port-r34a0/`，fork `fork-xmen-android6/`，`adbootanimation.zip`、`bootvideo*`）、`shots/`（00-before … 38-final-reboot 全过程截图）、`backup/r34a0-2026-12-26/`。

## 12. 已知限制与后续可调项

- 延迟接管而非即时 HOME 重映射：按 Home / 冷启动会先显示原 CyberUI 桌面约 6 秒；原桌面保持启用、未禁用（TCL 固件签名校验拒绝声明 HOME 的 APK）。
- 系统自带开机动画与 CyberUI 首页推广内容不变；非官方支持，固件更新可能影响接管或系统组件接口。
- 覆盖重装 APK 后需重设无障碍服务（方法见第 10 节）。
- 可继续定制：`config.xml` 中 dock 4 格应用与顺序、5/6 格布局、问候语、`themes/` 里的氛围光主题等尚未与用户确认。
- 回退：运行 `debloat/restore-port.ps1`（卸载 `com.port.tvhome.r34a0` 并清无障碍条目），`debloat/restore-debloat.ps1`（`pm unhide` 20 个包），电视即恢复原样。

## 13. 二次排查：开机仍出现“智能桌面启动中”广告（2026-12-26 晚间）

- 用户反馈：重启后开机仍有广告，画面提示“智能桌面启动中”。
- 在 `/system/bin/bootplayer` 提取到与用户描述完全一致的中文文案：“智能桌面启动中...”“广告剩余”“秒后可跳过广告”“返回键跳过”；`/system/bin/bootanimation` 中的字符串显示其读取 `/data/local/bootvideo/ts.ini`（`read ts.ini duration = %d` / `checkUserBootVideo is not exist`）并调用 bootplayer 播放 `/data/local/bootvideo` 下的开机视频，即“开机广告”。
- 设备上确实存在 `/data/local/bootvideo/`：`bootvideo.ts`（6.68 MB，H.264 + AAC，15 秒）、`bootvideo.zip`（6.42 MB）、`ts.ini`（`DURATION = 15`），修改时间为 2026-12-26 15:53（早于 16:32 首次备份和 16:35 去臃肿隐藏 20 个包）。拉取 `bootvideo.ts` 抽帧确认内容为湖南卫视/淘宝《你好星期六》15 秒广告，并非系统自带启动动画。
- 之前轮询监控从 ADB 恢复（约 54 秒）才开始，此时端口桌面已接管，漏掉了 ADB 可用前的 bootanimation/bootplayer 阶段，因此前一轮未发现这个缓存广告。
- 处置：备份 `ts.ini`、`bootvideo.zip`、`bootvideo.ts` 到本机 `work/`（`data_bootvideo*`）后，于设备执行 `rm -rf /data/local/bootvideo`。删除后 `/data/local` 仅剩 `tm/`、`tmp/`，不再存在 `bootanimation.zip`、`adbootanimation.zip`、`user_logo` 等其他自定义开机文件。
- 回归：重启电视后，ADB 恢复时 `mCurrentFocus` 为 `com.port.tvhome.r34a0/com.gathin.tvhome.MainActivity`，`/data/local/bootvideo` 未被重建（隐藏 20 个包保持生效），系统时间随后自动同步正常。删除该目录后，bootanimation 找不到 `ts.ini` 会回退到 `/system/media/bootanimation.zip` 的 TCL/FFALCON 自带开机动画，不再播放下载的“智能桌面启动中”广告视频。
- 仓库补充：新增 `ports/ffalcon-r34a0-api22/debloat/clear-boot-ad.ps1`（通过 `tools/tv.py` 删除 `/data/local/bootvideo` 并列出 `/data/local`）。