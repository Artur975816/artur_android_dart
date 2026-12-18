@echo off
setlocal
cd /d "%~dp0gadget_store"
if not exist "build\web\index.html" (
  echo Building the web client from source...
  call flutter pub get
  if errorlevel 1 goto failure
  call flutter build web --dart-define=LAN_SYNC=true --no-web-resources-cdn
  if errorlevel 1 goto failure
)
call Start_Artur777.cmd
exit /b %errorlevel%
:failure
echo Flutter is needed for a source checkout. The portable ZIP includes the web client.
pause
exit /b 1
