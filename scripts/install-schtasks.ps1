#Requires -Version 5.1
<#
.SYNOPSIS
    Horizon 日报 · 注册 Windows 任务计划（对应 macOS 的 launchd）

.DESCRIPTION
    把 scripts\run-daily.ps1 注册成每天固定时间跑的计划任务。
    默认每天 07:00，使用当前用户、普通权限（不需要管理员）。

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File scripts\install-schtasks.ps1
    powershell -ExecutionPolicy Bypass -File scripts\install-schtasks.ps1 -Time 08:30
    powershell -ExecutionPolicy Bypass -File scripts\install-schtasks.ps1 -RunNow
    powershell -ExecutionPolicy Bypass -File scripts\install-schtasks.ps1 -Uninstall
#>
[CmdletBinding()]
param(
    [string]$Time = '07:00',
    [switch]$Uninstall,
    [switch]$RunNow
)

$ErrorActionPreference = 'Stop'
$ProjectDir = Split-Path -Parent $PSScriptRoot
$TaskName = 'HorizonDaily'
$Runner = Join-Path $ProjectDir 'scripts\run-daily.ps1'

if ($Uninstall) {
    $existing = Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
    if ($existing) {
        Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false
        Write-Host "已删除任务: $TaskName"
    } else {
        Write-Host "任务不存在: $TaskName"
    }
    exit 0
}

if ($Time -notmatch '^([01]\d|2[0-3]):[0-5]\d$') {
    Write-Error "时间格式要 HH:mm，例如 07:00（收到: $Time）"
    exit 1
}

if (-not (Test-Path $Runner)) {
    Write-Error "找不到 $Runner"
    exit 1
}

$action = New-ScheduledTaskAction `
    -Execute 'powershell.exe' `
    -Argument "-NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$Runner`""

$trigger = New-ScheduledTaskTrigger -Daily -At $Time

$settings = New-ScheduledTaskSettingsSet `
    -StartWhenAvailable `
    -AllowStartIfOnBatteries `
    -DontStopIfGoingOnBatteries `
    -ExecutionTimeLimit (New-TimeSpan -Hours 1)

Register-ScheduledTask `
    -TaskName $TaskName `
    -Action $action `
    -Trigger $trigger `
    -Settings $settings `
    -Description 'Horizon 每日 AI 日报：抓取 -> 打分 -> 富化 -> 发邮件' `
    -Force | Out-Null

if ($LASTEXITCODE -ne 0) {
    Write-Error "注册任务失败"
    exit 1
}

Write-Host ""
Write-Host "已注册: $TaskName"
Write-Host "  时间: 每天 $Time（本机时区）"
Write-Host "  命令: powershell -File `"$Runner`""
Write-Host ""
Write-Host "验证: schtasks /Query /TN $TaskName"
Write-Host "立刻跑一次: powershell -ExecutionPolicy Bypass -File scripts\install-schtasks.ps1 -RunNow"
Write-Host "删除: powershell -ExecutionPolicy Bypass -File scripts\install-schtasks.ps1 -Uninstall"
Write-Host "日志: $ProjectDir\logs\daily-<日期>.log"

if ($RunNow) {
    Write-Host ""
    Write-Host "触发一次..."
    Start-ScheduledTask -TaskName $TaskName
    Write-Host "已触发。30 秒后看日志确认:"
    Write-Host ('  Get-Content "{0}" -Tail 30' -f (Join-Path $ProjectDir ('logs\daily-' + (Get-Date -Format 'yyyyMMdd') + '.log')))
}
