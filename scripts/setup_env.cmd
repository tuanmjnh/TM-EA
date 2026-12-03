@echo off
setlocal

chcp 65001 >nul
set "PYTHONIOENCODING=utf-8"

cd /d "%~dp0\.."
title TM-EA - KHOI TAO MOI TRUONG & CAI DAT THU VIEN

powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0setup_env.ps1" %*
set "EXIT_CODE=%ERRORLEVEL%"

echo.
pause
exit /b %EXIT_CODE%
