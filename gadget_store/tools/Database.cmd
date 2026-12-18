@echo off
setlocal
cd /d "%~dp0.."
if exist "runtime\python.exe" (
  set "TCL_LIBRARY=%CD%\runtime\tcl\tcl8.6"
  set "TK_LIBRARY=%CD%\runtime\tcl\tk8.6"
  runtime\python.exe -B tools\view_database.pyw
) else (
  python tools\view_database.pyw
)
if errorlevel 1 pause
