@echo off
rem Dynamic Python resolver for TM-EA (Windows / Python Install Manager aware)
rem Sets TM_EA_PY to the resolved python.exe path.

set "TM_EA_PY="
set "TM_EA_REPO=%~dp0.."

rem 1. Explicit override
if defined TM_EA_PYTHON (
    if exist "%TM_EA_PYTHON%" (
        set "TM_EA_PY=%TM_EA_PYTHON%"
        goto :found
    )
)

rem 2. Project .venv (skip if Low Mandatory Level, which blocks MT5 IPC named pipes)
if exist "%TM_EA_REPO%\.venv\Scripts\python.exe" (
    icacls "%TM_EA_REPO%\.venv\Scripts\python.exe" 2>nul | findstr /i /c:"Low Mandatory Level" >nul
    if errorlevel 1 (
        "%TM_EA_REPO%\.venv\Scripts\python.exe" -c "import ctypes, ssl" >nul 2>&1
        if not errorlevel 1 (
            set "TM_EA_PY=%TM_EA_REPO%\.venv\Scripts\python.exe"
            goto :found
        )
    )
)

rem 3. %LOCALAPPDATA%\TM-EA\.venv (Medium Integrity; works with MT5 IPC pipes)
if exist "%LOCALAPPDATA%\TM-EA\.venv\Scripts\python.exe" (
    "%LOCALAPPDATA%\TM-EA\.venv\Scripts\python.exe" -c "import ctypes, ssl" >nul 2>&1
    if not errorlevel 1 (
        set "TM_EA_PY=%LOCALAPPDATA%\TM-EA\.venv\Scripts\python.exe"
        goto :found
    )
)

rem 3b. Fallback to repo .venv if AppData venv does not exist
if exist "%TM_EA_REPO%\.venv\Scripts\python.exe" (
    "%TM_EA_REPO%\.venv\Scripts\python.exe" -c "import ctypes, ssl" >nul 2>&1
    if not errorlevel 1 (
        set "TM_EA_PY=%TM_EA_REPO%\.venv\Scripts\python.exe"
        goto :found
    )
)

rem 4. Read preferred version from .python-version (default 3.11)
set "TM_EA_PIN_VER=3.11"
if exist "%TM_EA_REPO%\.python-version" (
    for /f "usebackq tokens=1 delims= " %%V in ("%TM_EA_REPO%\.python-version") do (
        if not "%%V"=="" set "TM_EA_PIN_VER=%%V"
        goto :check_pinned
    )
)

:check_pinned
call :try_version %TM_EA_PIN_VER%
if defined TM_EA_PY goto :found

rem 5. Fallback compatible versions (3.11 - 3.14; skip 3.15+ due to MetaTrader5 wheel limit)
for %%V in (3.11 3.12 3.13 3.14) do (
    if not "%%V"=="%TM_EA_PIN_VER%" (
        call :try_version %%V
        if defined TM_EA_PY goto :found
    )
)

rem 6. Last resort: global python on PATH
for /f "delims=" %%P in ('where python 2^>nul') do (
    set "TM_EA_PY=%%P"
    goto :found
)

echo [ERROR] Khong tim thay Python tuong thich ^(3.11 - 3.14^).
echo Hay cai dat qua Python Install Manager: py install 3.11
exit /b 1

:try_version
set "_V=%~1"
set "_V_NODOT=%_V:.=%"

where py >nul 2>&1
if not errorlevel 1 (
    for /f "delims=" %%P in ('py -%_V% -c "import sys; print(sys.executable)" 2^>nul') do (
        if exist "%%P" (
            set "TM_EA_PY=%%P"
            exit /b 0
        )
    )
)

if exist "%LOCALAPPDATA%\Python\pythoncore-%_V%-64\python.exe" (
    set "TM_EA_PY=%LOCALAPPDATA%\Python\pythoncore-%_V%-64\python.exe"
    exit /b 0
)

if exist "%LOCALAPPDATA%\Programs\Python\Python%_V_NODOT%\python.exe" (
    set "TM_EA_PY=%LOCALAPPDATA%\Programs\Python\Python%_V_NODOT%\python.exe"
    exit /b 0
)
exit /b 1

:found
exit /b 0
