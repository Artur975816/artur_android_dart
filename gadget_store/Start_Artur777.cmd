@echo off
setlocal
cd /d "%~dp0"
set "DB=%LOCALAPPDATA%\GadgetStoreLan\orders.sqlite3"
if exist "runtime\python.exe" (
  "runtime\python.exe" tools\lan_server.py --bind 0.0.0.0 --port 8082 --database "%DB%"
) else (
  python tools\lan_server.py --bind 0.0.0.0 --port 8082 --database "%DB%"
)
if errorlevel 1 pause
