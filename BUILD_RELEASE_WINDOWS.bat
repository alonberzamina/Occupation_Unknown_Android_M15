@echo off
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0BUILD_RELEASE_WINDOWS.ps1"
if errorlevel 1 (
  echo.
  echo Release build did not complete.
  pause
  exit /b 1
)
echo.
pause
