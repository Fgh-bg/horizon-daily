#Requires -Version 5.1
<#
.SYNOPSIS
    Horizon 日报 · Windows 一键安装器

.DESCRIPTION
    检查环境、安装依赖、生成配置骨架。幂等：已存在的文件不会被覆盖。

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File scripts\install.ps1 -Check
    powershell -ExecutionPolicy Bypass -File scripts\install.ps1
#>
[CmdletBinding()]
param(
    [switch]$Check
)

$ErrorActionPreference = 'Stop'
$ProjectDir = Split-Path -Parent $PSScriptRoot
Set-Location -LiteralPath $ProjectDir

# PowerShell 5.1 的 Out-File -Encoding utf8 会写 BOM，Python 读 json 会炸，
# 所以统一用 .NET API 写无 BOM 的 UTF-8。
function Write-Utf8NoBom {
    param([string]$Path, [string]$Content)
    $enc = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($Path, $Content, $enc)
}

function Write-Ok   { param([string]$m) Write-Host ("  OK   {0}" -f $m) -ForegroundColor Green }
function Write-Warn { param([string]$m) Write-Host ("  WARN {0}" -f $m) -ForegroundColor Yellow }
function Write-Bad  { param([string]$m) Write-Host ("  FAIL {0}" -f $m) -ForegroundColor Red }

$missing = $false

Write-Host "== 1. 环境 =="

$gitCmd = Get-Command git -ErrorAction SilentlyContinue
if ($gitCmd) {
    $gitVer = (& git --version) -replace '^git version ', ''
    Write-Ok ("git {0}" -f $gitVer)
} else {
    Write-Bad "缺少 git —— winget install --id Git.Git -e"
    $missing = $true
}

$uvCmd = Get-Command uv -ErrorAction SilentlyContinue
if ($uvCmd) {
    $uvRaw = & uv --version
    $uvVer = ($uvRaw -split '\s+')[1]
    Write-Ok ("uv {0}" -f $uvVer)
} else {
    $uvLocal = Join-Path $env:USERPROFILE '.local\bin\uv.exe'
    if (Test-Path $uvLocal) {
        Write-Bad "uv 装了但不在 PATH —— 把 $env:USERPROFILE\.local\bin 加进 PATH 后重开终端"
    } else {
        Write-Bad '缺少 uv —— powershell -c "irm https://astral.sh/uv/install.ps1 | iex"'
    }
    $missing = $true
}

if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64') {
    Write-Warn "检测到 Windows on ARM64：brotli / aiohttp 没有 ARM64 预编译 wheel，uv sync 会退化成源码编译。"
    Write-Warn '  需要 MSVC 才能编译：winget install --id Microsoft.VisualStudio.2022.BuildTools -e --override "--add Microsoft.VisualStudio.Workload.VCTools"'
    Write-Warn "  普通 x86 Windows 没有这个问题。"
}

if ($missing) {
    Write-Host ""
    Write-Bad "先把上面 FAIL 的项装好，再重新跑一次。"
    exit 1
}

# 平台守卫：$IsWindows 在 PowerShell 5.1 里不存在，用 $env:OS 判断
if ($env:OS -ne 'Windows_NT') {
    Write-Warn "当前系统不是 Windows（检测到 '$env:OS'）—— macOS / Linux 请改用 scripts/install.sh。"
    if (-not $Check) {
        Write-Bad "已中止，避免在非 Windows 系统上误装。"
        exit 1
    }
}

# uv 的默认缓存/解释器目录在家目录，某些环境不可写 —— 一律导到项目内
$env:UV_CACHE_DIR = Join-Path $ProjectDir '.uv-cache'
$env:UV_PYTHON_INSTALL_DIR = Join-Path $ProjectDir '.uv-python'

Write-Host ""
Write-Host "== 2. 配置骨架 =="

$configPath = Join-Path $ProjectDir 'data\config.json'
$subsPath = Join-Path $ProjectDir 'data\subscribers.json'
$envPath = Join-Path $ProjectDir '.env'

if ($Check) {
    if (Test-Path $configPath) { Write-Ok "data\config.json 已存在" } else { Write-Warn "data\config.json 还没有（install 会从模板生成）" }
    if (Test-Path $envPath) { Write-Ok ".env 已存在" } else { Write-Warn ".env 还没有（install 会生成空骨架）" }
    if (Test-Path $subsPath) { Write-Ok "data\subscribers.json 已存在" } else { Write-Warn "data\subscribers.json 还没有" }
    Write-Host ""
    Write-Host "（-Check 模式，什么都没改）"
    exit 0
}

if (-not (Test-Path (Join-Path $ProjectDir 'data'))) {
    New-Item -ItemType Directory -Path (Join-Path $ProjectDir 'data') | Out-Null
}
if (-not (Test-Path (Join-Path $ProjectDir 'logs'))) {
    New-Item -ItemType Directory -Path (Join-Path $ProjectDir 'logs') | Out-Null
}

if (Test-Path $configPath) {
    Write-Ok "data\config.json 已存在，保留不动"
} else {
    Copy-Item -LiteralPath (Join-Path $ProjectDir 'templates\config.example.json') -Destination $configPath
    Write-Warn "已从模板生成 data\config.json —— 记得改 email.email_address"
}

if (Test-Path $subsPath) {
    Write-Ok "data\subscribers.json 已存在，保留不动"
} else {
    Write-Utf8NoBom -Path $subsPath -Content "[]`r`n"
    Write-Warn "已生成空的 data\subscribers.json —— 记得填收件人"
}

if (Test-Path $envPath) {
    Write-Ok ".env 已存在，保留不动"
} else {
    $envSkeleton = @"
# 填完这两行再跑
DEEPSEEK_API_KEY=
EMAIL_PASSWORD=
"@
    Write-Utf8NoBom -Path $envPath -Content ($envSkeleton + "`r`n")
    Write-Warn "已生成 .env 骨架 —— 需要填 DEEPSEEK_API_KEY 和 EMAIL_PASSWORD"
}

# 收紧 .env 权限：只允许当前用户读写（失败不影响安装）
try {
    & icacls $envPath /inheritance:r /grant:r ("{0}:F" -f $env:USERNAME) 2>&1 | Out-Null
} catch {
    Write-Host "  （.env 权限收紧跳过，不影响功能）" -ForegroundColor DarkGray
}

Write-Host ""
Write-Host "== 3. 依赖 =="
& uv sync --locked
if ($LASTEXITCODE -ne 0) {
    Write-Bad "uv sync 失败（exit $LASTEXITCODE）"
    exit 1
}
Write-Ok "依赖就绪（uv.lock 锁定版本）"

Write-Host ""
Write-Host "== 4. 还差什么 =="

$needs = $false
$envText = ''
if (Test-Path $envPath) { $envText = Get-Content -LiteralPath $envPath -Raw }

if ($envText -match '(?m)^DEEPSEEK_API_KEY=.+$') {
    Write-Ok "DEEPSEEK_API_KEY 已填"
} else {
    Write-Warn "DEEPSEEK_API_KEY 还是空的"
    $needs = $true
}

if ($envText -match '(?m)^EMAIL_PASSWORD=.+$') {
    Write-Ok "EMAIL_PASSWORD 已填"
} else {
    Write-Warn "EMAIL_PASSWORD 还是空的（QQ 邮箱要用 SMTP 授权码，不是登录密码）"
    $needs = $true
}

if (Select-String -LiteralPath $configPath -Pattern 'you@qq\.com' -Quiet) {
    Write-Warn "data\config.json 里 email.email_address 还是占位符 you@qq.com"
    $needs = $true
} else {
    Write-Ok "发件邮箱已设置"
}

$subsText = (Get-Content -LiteralPath $subsPath -Raw).Trim()
if ($subsText -eq '[]' -or $subsText -eq '') {
    Write-Warn "data\subscribers.json 是空的"
    $needs = $true
} else {
    Write-Ok "收件人已设置"
}

Write-Host ""
if ($needs) {
    Write-Host "填完上面 WARN 的项，然后跑:"
    Write-Host '  $env:PYTHONPATH = $PWD; uv run horizon --log-level INFO'
} else {
    Write-Host "配置齐了。跑一次试跑:"
    Write-Host '  $env:PYTHONPATH = $PWD; uv run horizon --log-level INFO'
    Write-Host ""
    Write-Host "成功标志: 日志里出现 'Sent summary to <邮箱>' 且退出码 0。"
    Write-Host "然后装定时任务:"
    Write-Host '  powershell -ExecutionPolicy Bypass -File scripts\install-schtasks.ps1'
}
