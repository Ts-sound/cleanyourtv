# 恢复脚本：把 debloat.txt 中禁用的包逐条 `pm enable`。
# 用法（在仓库根目录执行）：
#   .\ports\tcl-ak30a5-android9\debloat\restore-debloat.ps1
#   .\ports\tcl-ak30a5-android9\debloat\restore-debloat.ps1 -TvHost 192.168.1.15
param([string]$TvHost = "192.168.1.15")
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
    $r = & $py -I $tv "pm enable $p" 2>&1 | Out-String
    Write-Output ("{0} -> {1}" -f $p, ($r.Trim() -replace '\s+', ' '))
}
Write-Output "完成。建议重启电视后确认：tools\venv\Scripts\python.exe -I tools\tv.py `"pm list packages -d`""