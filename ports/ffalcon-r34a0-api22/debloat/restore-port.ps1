# 还原 r34a0 端口桌面（卸载 TV 桌面 r34a0、关闭无障碍接管）
param([string]$TvHost = "192.168.1.14")
$py = Join-Path $PSScriptRoot "..\..\..\tools\venv\Scripts\python.exe"
$tv = Join-Path $PSScriptRoot "..\..\..\tools\tv.py"
$env:TV_HOST = $TvHost
& $py -I $tv "settings put secure enabled_accessibility_services null; settings delete secure enabled_accessibility_services; settings put secure accessibility_enabled 0"
& $py -I $tv "pm uninstall com.port.tvhome.r34a0"
& $py -I $tv "rm -f /sdcard/tvhome-r34a0*.apk"
Write-Output "已卸载 com.port.tvhome.r34a0 并关闭无障碍接管；原系统 CyberUI 桌面保持启用，Home 键会回到原桌面。"
