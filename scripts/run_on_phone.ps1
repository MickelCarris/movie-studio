# Build and run the debug app on a USB-connected Android phone, pointed at
# this laptop's backend over Wi-Fi.
#
# Usage:
#   powershell -ExecutionPolicy Bypass -File D:\movie_studio\scripts\run_on_phone.ps1
#   (add -Install to only build the APK and install it with adb, without flutter run)
#
# Start scripts\start_backend_lan.ps1 in another window first.

param(
    [int]$Port = 8000,
    [switch]$Install
)

$ErrorActionPreference = 'Stop'
$project = Join-Path $PSScriptRoot '..' | Resolve-Path

$ip = Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
    Where-Object { $_.InterfaceAlias -match 'Wi-?Fi|Wireless|WLAN' -and $_.IPAddress -notlike '169.254*' } |
    Select-Object -First 1 -ExpandProperty IPAddress
if (-not $ip) { throw 'No Wi-Fi IP address found. Connect the laptop to Wi-Fi first.' }

$apiUrl = "http://${ip}:$Port"
Write-Host "App will use backend: $apiUrl" -ForegroundColor Green

Set-Location $project
if ($Install) {
    flutter build apk --debug "--dart-define=API_BASE_URL=$apiUrl"
    if ($LASTEXITCODE -ne 0) { throw 'Build failed.' }
    adb install -r build\app\outputs\flutter-apk\app-debug.apk
} else {
    flutter run "--dart-define=API_BASE_URL=$apiUrl"
}
