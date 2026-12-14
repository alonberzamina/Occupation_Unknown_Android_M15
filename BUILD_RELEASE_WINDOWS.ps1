$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot

Write-Host "Occupation Unknown M15 - Release APK build" -ForegroundColor Cyan
Write-Host ""

if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
    throw "Flutter was not found in PATH."
}

Write-Host "Cleaning..."
flutter clean

Write-Host ""
Write-Host "Fetching packages..."
flutter pub get

Write-Host ""
Write-Host "Analyzing..."
flutter analyze

Write-Host ""
Write-Host "Running tests..."
flutter test

Write-Host ""
Write-Host "Building APK..."
flutter build apk --release

$apk = Join-Path $PSScriptRoot "build\app\outputs\flutter-apk\app-release.apk"
if (Test-Path $apk) {
    Write-Host ""
    Write-Host "SUCCESS" -ForegroundColor Green
    Write-Host "APK: $apk"
} else {
    throw "Build finished but app-release.apk was not found."
}
