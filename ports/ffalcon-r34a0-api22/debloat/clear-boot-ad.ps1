# 清除开机广告视频缓存（/data/local/bootvideo）
# 来源：TCL 系统 /system/bin/bootanimation 会在开机时读取 /data/local/bootvideo/ts.ini
# 并由 /system/bin/bootplayer 播放 bootvideo.ts（画面带“智能桌面启动中...”与“广告剩余 X 秒”）。
# 删除后重启电视会回退到系统自带 TCL/FFALCON 开机动画，不再播放下载的广告视频。
param([string]$TvHost = "192.168.1.14")
$py = Join-Path $PSScriptRoot "..\..\..\tools\venv\Scripts\python.exe"
$tv = Join-Path $PSScriptRoot "..\..\..\tools\tv.py"
$env:TV_HOST = $TvHost
& $py -I $tv "ls -la /data/local/bootvideo 2>&1"
& $py -I $tv "rm -rf /data/local/bootvideo; sync; ls -la /data/local"
Write-Output "已清除 /data/local/bootvideo；请重启电视确认不再出现开机广告。"
