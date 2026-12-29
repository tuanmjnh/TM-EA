# TM-EA AI Trade - Paper Runner
param (
    [string]$Symbol = "XAUUSDm",
    [int]$Interval = 30,
    [string]$TerminalPath = "D:\Trading\TM_AI_Trade\terminal64.exe",
    [switch]$NoAI,
    [switch]$FastAI,
    [switch]$AllowOffSession
)

$OutputEncoding = [System.Text.Encoding]::UTF8
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location (Join-Path $ScriptDir "..")
. (Join-Path $ScriptDir "_resolve_python.ps1")

Write-Host "=================================================================" -ForegroundColor Cyan
Write-Host " 📝 TM-EA AI TRADE ORCHESTRATOR — PAPER FORWARD DEMO (v5.6)" -ForegroundColor Green
Write-Host "=================================================================" -ForegroundColor Cyan
Write-Host " 🔍 Chế độ phân tích mô phỏng ảo:" -ForegroundColor White
Write-Host " - Quét nến thời gian thực từ MT5 Exness / Demo" -ForegroundColor Gray
Write-Host " - Thẩm định qua Hội đồng AI (hoặc --no-ai / --fast-ai)" -ForegroundColor Gray
Write-Host " - Thẩm định an toàn qua Hard RiskGate" -ForegroundColor Gray
Write-Host " - Ghi nhận bằng chứng vào data/results.db (KHÔNG VÀO LỆNH THẬT)" -ForegroundColor Yellow
if ($TerminalPath) { Write-Host " 🖥️ MT5 Instance: $TerminalPath" -ForegroundColor Gray }
Write-Host " 🐍 Python: $TM_EA_PY" -ForegroundColor DarkGray
Write-Host "=================================================================`n" -ForegroundColor Cyan

$argsList = @("-m", "ai_trade.runner", "--mode", "paper", "--symbol", $Symbol, "--interval", "$Interval")
if ($TerminalPath) { $argsList += @("--terminal-path", $TerminalPath) }
if ($NoAI) { $argsList += "--no-ai" }
if ($FastAI) { $argsList += "--fast-ai" }
if ($AllowOffSession) { $argsList += "--allow-off-session" }

& $TM_EA_PY @argsList
