@echo off
setlocal
set "mode=menu"
if /i "%~1"=="diagnose" set "mode=diagnose"
if /i "%~1"=="report" set "mode=report"
if /i "%~1"=="repair" set "mode=repair"
if not "%~1"=="" if "%mode%"=="menu" exit /b 2
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -File "%~dp0Doctor.ps1" -Action %mode%
set "result=%errorlevel%"
if "%mode%"=="menu" pause
exit /b %result%
