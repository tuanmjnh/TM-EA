# TM-EA Initial Environment & Dependencies Setup (Python Install Manager aware)
param(
    [switch]$ForceRebuild,
    [switch]$UseLocalAppData
)

$ErrorActionPreference = "Stop"
$OutputEncoding = [System.Text.Encoding]::UTF8
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RepoRoot = Split-Path -Parent $ScriptDir
Set-Location $RepoRoot

. (Join-Path $ScriptDir "_resolve_python.ps1")
$BasePython = Resolve-TmEaPython -BaseOnly
$RepoVenvDir = Join-Path $RepoRoot ".venv"
$AppDataVenvDir = Join-Path $env:LOCALAPPDATA "TM-EA\.venv"
$ReqFile = Join-Path $RepoRoot "ai_trade\requirements.txt"

Write-Host "=================================================================" -ForegroundColor Cyan
Write-Host " TM-EA - KHOI TAO MOI TRUONG PYTHON & CAI DAT THU VIEN" -ForegroundColor Green
Write-Host "=================================================================" -ForegroundColor Cyan
Write-Host " Base Python phat hien: $BasePython" -ForegroundColor Yellow

function Test-HealthyVenv {
    param([string]$VenvPath)
    $py = Join-Path $VenvPath "Scripts\python.exe"
    if (-not (Test-Path $py)) { return $false }
    try {
        & $py -c "import ctypes, ssl, pip; print('OK')" >$null 2>&1
        return ($LASTEXITCODE -eq 0)
    } catch {
        return $false
    }
}

function New-HealthyVenv {
    param([string]$VenvPath)
    if (Test-Path $VenvPath) {
        Remove-Item -Recurse -Force $VenvPath
    }
    $parent = Split-Path -Parent $VenvPath
    if (-not (Test-Path $parent)) {
        New-Item -ItemType Directory -Path $parent -Force | Out-Null
    }
    & $BasePython -m venv $VenvPath >$null 2>&1
    if ($LASTEXITCODE -ne 0 -or -not (Test-HealthyVenv $VenvPath)) {
        if (Test-Path $VenvPath) {
            Remove-Item -Recurse -Force $VenvPath -ErrorAction SilentlyContinue
        }
        return $false
    }
    return $true
}

$RepoHasLowIntegrity = $false
try {
    $repoAcl = (icacls $RepoRoot 2>$null | Out-String)
    if ($repoAcl -match "Low Mandatory Level") {
        $RepoHasLowIntegrity = $true
    }
} catch {}

$VenvDir = $null
if (-not $UseLocalAppData -and -not $RepoHasLowIntegrity) {
    if (-not $ForceRebuild -and (Test-HealthyVenv $RepoVenvDir)) {
        $VenvDir = $RepoVenvDir
        Write-Host " [1/3] Su dung .venv hien co: $VenvDir" -ForegroundColor Gray
    } else {
        Write-Host " [1/3] Dang tao moi truong ao .venv tai thu muc du an..." -ForegroundColor White
        if (New-HealthyVenv $RepoVenvDir) {
            $VenvDir = $RepoVenvDir
        } else {
            Write-Host " [WARN] .venv trong thu muc du an bi han che khoi tao DLL. Chuyen sang %LOCALAPPDATA%\TM-EA\.venv..." -ForegroundColor Yellow
        }
    }
} elseif ($RepoHasLowIntegrity) {
    Write-Host " [INFO] Thu muc du an co nhan Low Mandatory Level (chan MT5 IPC pipe) -> dung %LOCALAPPDATA%\TM-EA\.venv." -ForegroundColor Yellow
    if (Test-Path $RepoVenvDir) {
        Remove-Item -Recurse -Force $RepoVenvDir -ErrorAction SilentlyContinue
    }
}

if (-not $VenvDir) {
    if (-not $ForceRebuild -and (Test-HealthyVenv $AppDataVenvDir)) {
        $VenvDir = $AppDataVenvDir
        Write-Host " [1/3] Su dung .venv hien co: $VenvDir" -ForegroundColor Gray
    } else {
        Write-Host " [1/3] Dang tao moi truong ao tai $AppDataVenvDir..." -ForegroundColor White
        if (-not (New-HealthyVenv $AppDataVenvDir)) {
            throw "Tao moi truong ao that bai tai ca $RepoVenvDir va $AppDataVenvDir."
        }
        $VenvDir = $AppDataVenvDir
    }
}

$VenvPython = Join-Path $VenvDir "Scripts\python.exe"
$ActivatePs1 = Join-Path $VenvDir "Scripts\Activate.ps1"

Write-Host " [2/3] Dang nang cap pip & cai dat thu vien tu ai_trade/requirements.txt..." -ForegroundColor White
& $VenvPython -m pip install --upgrade pip
if ($LASTEXITCODE -ne 0) {
    throw "Nang cap pip that bai."
}
& $VenvPython -m pip install -r $ReqFile
if ($LASTEXITCODE -ne 0) {
    throw "Cai dat thu vien tu $ReqFile that bai."
}

Write-Host " [3/3] Dang kiem tra import va chay pytest..." -ForegroundColor White
& $VenvPython -c "import MetaTrader5, fastmcp, pydantic; print('[OK] Core imports verified:', MetaTrader5.__name__, fastmcp.__name__, pydantic.__name__)"
if ($LASTEXITCODE -ne 0) {
    throw "Kiem tra import thu vien that bai."
}
& $VenvPython -m pytest -v
if ($LASTEXITCODE -ne 0) {
    throw "Pytest co test that bai."
}

Write-Host "`n=================================================================" -ForegroundColor Green
Write-Host " HOAN TAT CAI DAT MOI TRUONG TM-EA" -ForegroundColor Green
Write-Host " Venv dang dung: $VenvDir" -ForegroundColor Cyan
Write-Host " Kich hoat thu cong khi can: `"$ActivatePs1`"" -ForegroundColor Cyan
Write-Host "=================================================================" -ForegroundColor Green
