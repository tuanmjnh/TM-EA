# Dynamic Python resolver for TM-EA (Windows / Python Install Manager aware)
# Priority:
#   1. $env:TM_EA_PYTHON (explicit override)
#   2. <repo>\.venv\Scripts\python.exe (project virtualenv, verified ctypes/ssl)
#   3. %LOCALAPPDATA%\TM-EA\.venv\Scripts\python.exe (fallback virtualenv when repo folder blocks DLL init)
#   4. Target version from <repo>\.python-version (default: 3.11) via py launcher or Python Install Manager
#   5. Compatible fallback versions (3.11, 3.12, 3.13, 3.14) via py launcher / %LOCALAPPDATA%\Python\pythoncore-*-64
#   6. Global python on PATH (last resort; warns if >= 3.15)

function Resolve-TmEaPython {
    param(
        [switch]$BaseOnly
    )

    $repoRoot = Split-Path -Parent $PSScriptRoot
    $supportedVersions = @("3.11", "3.12", "3.13", "3.14")

    # Read preferred version from .python-version if present
    $pinFile = Join-Path $repoRoot ".python-version"
    $preferredVersion = "3.11"
    if (Test-Path $pinFile) {
        $rawPin = (Get-Content $pinFile -First 1 -ErrorAction SilentlyContinue)
        if ($rawPin) {
            $trimmed = $rawPin.Trim()
            if ($trimmed -match '^(\d+\.\d+)') {
                $preferredVersion = $Matches[1]
            }
        }
    }

    $orderedVersions = @($preferredVersion) + ($supportedVersions | Where-Object { $_ -ne $preferredVersion })

    function Test-PythonExe {
        param([string]$ExePath, [switch]$RequireCompatible)
        if (-not $ExePath -or -not (Test-Path $ExePath)) { return $false }
        try {
            $ver = & $ExePath -c "import sys, ctypes, ssl; print(f'{sys.version_info.major}.{sys.version_info.minor}')" 2>$null
            if ($LASTEXITCODE -ne 0 -or -not $ver) { return $false }
            if ($RequireCompatible) {
                $parts = $ver.Trim().Split('.')
                if ([int]$parts[0] -ne 3 -or [int]$parts[1] -lt 11 -or [int]$parts[1] -gt 14) {
                    return $false
                }
            }
            return $true
        } catch {
            return $false
        }
    }

    # 1. Explicit override
    if ($env:TM_EA_PYTHON -and (Test-PythonExe $env:TM_EA_PYTHON)) {
        return $env:TM_EA_PYTHON
    }

    # 2. Project .venv & %LOCALAPPDATA%\TM-EA\.venv
    # Note: Skip <repo>\.venv if its folder carries Low Mandatory Level (blocks MT5 IPC named pipes)
    if (-not $BaseOnly) {
        $repoVenvPy = Join-Path $repoRoot ".venv\Scripts\python.exe"
        $appDataVenvPy = Join-Path $env:LOCALAPPDATA "TM-EA\.venv\Scripts\python.exe"

        $repoHasLowIntegrity = $false
        if (Test-Path $repoVenvPy) {
            try {
                $aclText = (icacls $repoVenvPy 2>$null | Out-String)
                if ($aclText -match "Low Mandatory Level") {
                    $repoHasLowIntegrity = $true
                }
            } catch {}
        }

        if (-not $repoHasLowIntegrity -and (Test-PythonExe $repoVenvPy)) {
            return $repoVenvPy
        }
        if (Test-PythonExe $appDataVenvPy) {
            return $appDataVenvPy
        }
        if (Test-PythonExe $repoVenvPy) {
            return $repoVenvPy
        }
    }

    # 3. Query Python Install Manager / py launcher and standard install paths
    $pyCmd = Get-Command py -ErrorAction SilentlyContinue
    foreach ($ver in $orderedVersions) {
        if ($pyCmd) {
            try {
                $exe = & py "-$ver" -c "import sys; print(sys.executable)" 2>$null
                if ($LASTEXITCODE -eq 0 -and $exe -and (Test-PythonExe $exe.Trim() -RequireCompatible)) {
                    return $exe.Trim()
                }
            } catch {}
        }

        $verNoDot = $ver.Replace(".", "")
        $candidates = @(
            (Join-Path $env:LOCALAPPDATA "Python\pythoncore-$ver-64\python.exe"),
            (Join-Path $env:LOCALAPPDATA "Programs\Python\Python$verNoDot\python.exe")
        )
        foreach ($cand in $candidates) {
            if (Test-PythonExe $cand -RequireCompatible) {
                return $cand
            }
        }
    }

    # 4. Scan any remaining PythonCore 3.11-3.14 folders under %LOCALAPPDATA%\Python
    $pyMgrRoot = Join-Path $env:LOCALAPPDATA "Python"
    if (Test-Path $pyMgrRoot) {
        $dirs = Get-ChildItem -Path $pyMgrRoot -Directory -Filter "pythoncore-3.*-64" -ErrorAction SilentlyContinue |
            Sort-Object Name
        foreach ($d in $dirs) {
            $cand = Join-Path $d.FullName "python.exe"
            if (Test-PythonExe $cand -RequireCompatible) {
                return $cand
            }
        }
    }

    # 5. Last resort: global python on PATH
    $globalPy = Get-Command python -ErrorAction SilentlyContinue
    if ($globalPy) {
        if (-not (Test-PythonExe $globalPy.Source -RequireCompatible)) {
            Write-Warning "TM-EA: Python on PATH ($($globalPy.Source)) may be outside 3.11-3.14; MetaTrader5 requires Python 3.11-3.14."
        }
        return $globalPy.Source
    }

    throw "No compatible Python (3.11 - 3.14) found. Install via Python Install Manager: py install 3.11"
}

$TM_EA_PY = Resolve-TmEaPython
