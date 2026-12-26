# 恢复脚本：把 r34a0-debloat.txt 中隐藏的包逐条 `pm unhide`（本固件 pm enable 不能撤销 hide）。
# 用法（在仓库根目录执行）：
#   .\work\r34a0-restore.ps1            # 默认电视 192.168.1.14
#   .\work\r34a0-restore.ps1 -TvHost 192.168.1.14
param([string]$TvHost = "192.168.1.14")
$ErrorActionPreference = "Stop"
$repo = Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $PSScriptRoot))
$py = Join-Path $repo "tools\venv\Scripts\python.exe"
$tv = Join-Path $repo "tools\tv.py"
$list = Join-Path $PSScriptRoot "debloat.txt"
if (-not (Test-Path -LiteralPath $tv)) { throw "未找到 $tv，请在 clone 的 cleanyourTV 仓库内运行" }
$env:TV_HOST = $TvHost
$OutputEncoding = New-Object System.Text.UTF8Encoding $false
$pkgs = Get-Content -LiteralPath $list -Encoding UTF8 | ForEach-Object { ($_ -replace '#.*$', '').Trim() } | Where-Object { $_ }
foreach ($p in $pkgs) {
    $r = & $py -I $tv "pm unhide $p" 2>&1 | Out-String
    Write-Output ("{0} -> {1}" -f $p, ($r.Trim() -replace '\s+', ' '))
}
Write-Output "完成。建议重启电视后确认已恢复：tools\venv\Scripts\python.exe -I tools\tv.py `"pm list packages`""