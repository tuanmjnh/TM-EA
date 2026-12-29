@echo off
setlocal

rem Enable UTF-8 for Vietnamese diacritics
chcp 65001 >nul
set "PYTHONIOENCODING=utf-8"

cd /d "%~dp0\.."

title TM-EA AI Trade - LIVE FORWARD DEMO RUNNER

if not defined MT5_TERMINAL_PATH (
    set "MT5_TERMINAL_PATH=D:\Trading\TM_AI_Trade\terminal64.exe"
)

if exist "config\ai\KILL" (
    echo [CANH BAO KHAN CAP] Phat hien file co ngat: config\ai\KILL!
    echo He thong dang bi khoa an toan. Vui long chay scripts\resume_trading.cmd de mo lai.
    echo.
    pause
    exit /b 1
)

echo [MT5 INSTANCE] %MT5_TERMINAL_PATH%
if not exist "%MT5_TERMINAL_PATH%" (
    echo [LOI] Khong tim thay MT5 portable: %MT5_TERMINAL_PATH%
    pause
    exit /b 1
)

call "%~dp0_resolve_python.cmd" || exit /b 1
"%TM_EA_PY%" -m ai_trade.runner --mode live --symbol XAUUSDm --lot 0.01 --interval 30 --terminal-path "%MT5_TERMINAL_PATH%"

pause
endlocal
