# Compile all 9 MQL5 EAs and sync .ex5/.mq5 + Include headers into D:\Trading\TM_* and main MT5 terminal
param (
    [string]$TradingRoot = "D:\Trading",
    [string]$MetaEditor = "C:\Program Files\MetaTrader 5\MetaEditor64.exe",
    [string]$MainTermData = "C:\Users\tuanmjnh\AppData\Roaming\MetaQuotes\Terminal\D0E8209F77C8CF37AD8BF550E51FF075"
)

$OutputEncoding = [System.Text.Encoding]::UTF8
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

$RepoRoot = Split-Path -Parent $PSScriptRoot
$IncDir = "$MainTermData\MQL5"
$ExpertsDir = "$RepoRoot\MQL5\Experts"

$eas = Get-ChildItem "$ExpertsDir\*.mq5" | Sort-Object Name
foreach ($ea in $eas) {
    $log = "$RepoRoot\tests\compile-$($ea.BaseName).log"
    & $MetaEditor "/compile:$($ea.FullName)" "/inc:$IncDir" "/log:$log" | Out-Null
    Start-Sleep -Milliseconds 400
    $res = (Get-Content $log -ErrorAction SilentlyContinue | Select-String "Result:")
    Write-Host "$($ea.Name): $res" -ForegroundColor Cyan

    $ex5 = [IO.Path]::ChangeExtension($ea.FullName, ".ex5")
    if (-not (Test-Path $ex5)) { continue }

    # 1. Sync to main MT5 terminal
    $mainDst = "$IncDir\Experts\TM"
    New-Item -ItemType Directory -Force -Path $mainDst | Out-Null
    Copy-Item $ex5 "$mainDst\$($ea.BaseName).ex5" -Force
    Copy-Item $ea.FullName "$mainDst\$($ea.Name)" -Force

    # 2. Sync to dedicated portable instance in D:\Trading\<BotName> if present
    $instDir = Join-Path $TradingRoot $ea.BaseName
    if (Test-Path $instDir) {
        $instExp = "$instDir\MQL5\Experts\TM"
        New-Item -ItemType Directory -Force -Path $instExp | Out-Null
        Copy-Item $ex5 "$instExp\$($ea.BaseName).ex5" -Force
        Copy-Item $ea.FullName "$instExp\$($ea.Name)" -Force

        # Sync Include headers
        New-Item -ItemType Directory -Force -Path "$instDir\MQL5\Include\TM_EA" | Out-Null
        New-Item -ItemType Directory -Force -Path "$instDir\MQL5\Include\TM_Equilibrium" | Out-Null
        Copy-Item "$RepoRoot\MQL5\Include\TM_EA\*.mqh" "$instDir\MQL5\Include\TM_EA\" -Force
        Copy-Item "$RepoRoot\MQL5\Include\TM_Equilibrium\*.mqh" "$instDir\MQL5\Include\TM_Equilibrium\" -Force
        Write-Host "  -> Synced to $instDir" -ForegroundColor Green
    }
}

# Sync Include headers to main MT5 terminal
Copy-Item "$RepoRoot\MQL5\Include\TM_EA\*.mqh" "$IncDir\Include\TM_EA\" -Force
Copy-Item "$RepoRoot\MQL5\Include\TM_Equilibrium\*.mqh" "$IncDir\Include\TM_Equilibrium\" -Force
Write-Host "`nDONE syncing all bots & headers." -ForegroundColor Yellow
