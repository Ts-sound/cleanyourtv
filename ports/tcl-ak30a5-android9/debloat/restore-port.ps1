# 还原 TCL ak30a5 端口桌面（卸载端口应用、关闭无障碍接管）
param([string]$TvHost = "192.168.1.15")
$py = Join-Path $PSScriptRoot "..\..\..\tools\venv\Scripts\python.exe"
$tv = Join-Path $PSScriptRoot "..\..\..\tools\tv.py"
$env:TV_HOST = $TvHost
& $py -I $tv "settings put secure enabled_accessibility_services null; settings delete secure enabled_accessibility_services; settings put secure accessibility_enabled 0"
& $py -I $tv "pm uninstall com.port.tvhome.ak30a5"
& $py -I $tv "rm -f /sdcard/Android/data/com.port.tvhome.ak30a5/files/config.json"
Write-Output "已卸载 com.port.tvhome.ak30a5 并关闭无障碍接管；原系统 CyberUI 桌面保持启用，Home 键会回到原桌面。"