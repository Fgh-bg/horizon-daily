#Requires -Version 5.1
<#
.SYNOPSIS
    Horizon 每日运行（Windows 版，对应 scripts/daily-run.sh）

.DESCRIPTION
    读取 .env -> 设置项目内 uv 目录 -> uv sync -> uv run horizon -> 写日志。
    由任务计划程序（scripts\install-schtasks.ps1）调用，也可以手动跑。
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$ProjectDir = Split-Path -Parent $PSScriptRoot
Set-Location -LiteralPath $ProjectDir

# ---- .env -> 进程环境变量（跳过注释行和空行） ----
$envFile = Join-Path $ProjectDir '.env'
if (Test-Path $envFile) {
    Get-Content -LiteralPath $envFile | ForEach-Object {
        if ($_ -match '^\s*([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.*?)\s*$') {
            [Environment]::SetEnvironmentVariable($matches[1], $matches[2], 'Process')
        }
    }
}

$env:UV_CACHE_DIR = Join-Path $ProjectDir '.uv-cache'
$env:UV_PYTHON_INSTALL_DIR = Join-Path $ProjectDir '.uv-python'
$env:PYTHONPATH = $ProjectDir

$LogDir = Join-Path $ProjectDir 'logs'
if (-not (Test-Path $LogDir)) { New-Item -ItemType Directory -Path $LogDir | Out-Null }
$LogFile = Join-Path $LogDir ('daily-' + (Get-Date -Format 'yyyyMMdd') + '.log')

$stamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
"[$stamp] Starting Horizon daily run..." | Tee-Object -FilePath $LogFile -Append

& uv sync --locked --quiet 2>&1 | Tee-Object -FilePath $LogFile -Append
if ($LASTEXITCODE -ne 0) {
    "[ERROR] uv sync failed (exit $LASTEXITCODE)" | Tee-Object -FilePath $LogFile -Append
    exit 1
}

& uv run horizon --log-level INFO 2>&1 | Tee-Object -FilePath $LogFile -Append
$code = $LASTEXITCODE

if ($code -eq 0) {
    "[DONE] exit 0" | Tee-Object -FilePath $LogFile -Append
} else {
    "[FAILED] exit $code" | Tee-Object -FilePath $LogFile -Append
}

exit $code
