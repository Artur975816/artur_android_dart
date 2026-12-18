@echo off
setlocal
cd /d "%~dp0"
set "DB=%LOCALAPPDATA%\GadgetStoreLan\orders.sqlite3"
set "PY=python"
if exist "runtime\python.exe" set "PY=runtime\python.exe"
set "OPEN=--open-browser"
if defined GADGET_NO_BROWSER set "OPEN="
"%PY%" -B tools\lan_server.py --bind 0.0.0.0 --port 8082 --database "%DB%" %OPEN%
if errorlevel 1 (
  echo Check port 8082. Close any previous store server before restarting.
  pause
  exit /b 1
)
