# Runs Kotobako in Chrome with a Chrome profile that is kept between launches, so progress, settings and
# collections saved in the browser are still there next time.
#   .\run_web.ps1            (debug, hot reload)
#   .\run_web.ps1 --release
# Plain `flutter run -d chrome` opens a fresh, empty Chrome profile each time and starts with no progress.
$flutter = if (Get-Command flutter -ErrorAction SilentlyContinue) { 'flutter' } else { 'D:\flutter\bin\flutter.bat' }
$profileDir = Join-Path $env:LOCALAPPDATA 'Kotobako\chrome-profile'
New-Item -ItemType Directory -Force $profileDir | Out-Null
Set-Location $PSScriptRoot
& $flutter run -d chrome --web-port 5180 "--web-browser-flag=--user-data-dir=$profileDir" @args
