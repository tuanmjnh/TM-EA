@echo off
setlocal

rem Enable UTF-8 for Vietnamese diacritics
chcp 65001 >nul
set "PYTHONIOENCODING=utf-8"

cd /d "%~dp0\.."

title TM-EA AI Trade - PAPER FORWARD DEMO RUNNER

call "%~dp0_resolve_python.cmd" || exit /b 1
"%TM_EA_PY%" -m ai_trade.runner --mode paper --symbol XAUUSDm --interval 30

pause
endlocal
