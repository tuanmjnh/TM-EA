# TM-EA AI Trade - Go-Live Readiness Dashboard
param (
    [switch]$Sync = $true,
    [int]$Days = 30,
    [string]$TerminalPath = "D:\Trading\TM_AI_Trade\terminal64.exe",
    [double]$InitialEquity = 5000.0,
    [string]$Currency = "USD"
)

$OutputEncoding = [System.Text.Encoding]::UTF8
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location (Join-Path $ScriptDir "..")
. (Join-Path $ScriptDir "_resolve_python.ps1")

Write-Host "=================================================================" -ForegroundColor Cyan
Write-Host " 📊 TM-EA AI TRADE — BẢNG ĐIỀU KHIỂN & ĐÁNH GIÁ GO-LIVE (PHASE 4)" -ForegroundColor Green
Write-Host " 🐍 Python: $TM_EA_PY" -ForegroundColor DarkGray
Write-Host "=================================================================`n" -ForegroundColor Cyan

$argsList = @("-m", "ai_trade.reporting.dashboard", "--days", "$Days", "--initial-equity", "$InitialEquity", "--currency", $Currency)
if ($Sync) { $argsList += "--sync" }
if ($TerminalPath) { $argsList += @("--terminal-path", $TerminalPath) }

& $TM_EA_PY @argsList

Write-Host "`n"
Read-Host "Nhấn phím Enter để đóng cửa sổ"
