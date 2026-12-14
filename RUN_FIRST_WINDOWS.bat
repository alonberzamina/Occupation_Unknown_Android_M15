@echo off
setlocal
cd /d "%~dp0"

echo Occupation Unknown M15 - Project setup
echo.

where flutter >nul 2>nul
if errorlevel 1 (
  echo ERROR: Flutter was not found in PATH.
  pause
  exit /b 1
)

echo Fetching packages...
call flutter pub get
if errorlevel 1 goto :fail

echo.
echo Running analyzer...
call flutter analyze
if errorlevel 1 goto :fail

echo.
echo Running tests...
call flutter test
if errorlevel 1 goto :fail

echo.
echo Setup checks passed.
echo For a release APK, run BUILD_RELEASE_WINDOWS.bat
pause
exit /b 0

:fail
echo.
echo Setup failed. Review the output above.
pause
exit /b 1
