@echo off
setlocal

rem Enable UTF-8 for Vietnamese diacritics
chcp 65001 >nul
set "PYTHONIOENCODING=utf-8"

cd /d "%~dp0\.."

title TM-EA AI Trade - PAPER FORWARD DEMO RUNNER

if not defined MT5_TERMINAL_PATH (
    set "MT5_TERMINAL_PATH=D:\Trading\TM_AI_Trade\terminal64.exe"
)

echo [MT5 INSTANCE] %MT5_TERMINAL_PATH%
call "%~dp0_resolve_python.cmd" || exit /b 1
"%TM_EA_PY%" -m ai_trade.runner --mode paper --symbol XAUUSDm --interval 30 --terminal-path "%MT5_TERMINAL_PATH%"

pause
endlocal
