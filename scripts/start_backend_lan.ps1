# Start the Movie Studio backend so a phone on the same Wi-Fi can reach it.
#
# Usage (from any folder):
#   powershell -ExecutionPolicy Bypass -File D:\movie_studio\scripts\start_backend_lan.ps1
#
# Listens on all network interfaces (0.0.0.0) port 8000. The backend has no
# login, so only do this on your own trusted home Wi-Fi, never on public Wi-Fi.
# Stop it with Ctrl+C.

param(
    [int]$Port = 8000
)

$ErrorActionPreference = 'Stop'
$backend = Join-Path $PSScriptRoot '..\backend' | Resolve-Path

# Find the Wi-Fi IPv4 address (falls back to any non-virtual adapter).
$ip = Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
    Where-Object { $_.InterfaceAlias -match 'Wi-?Fi|Wireless|WLAN' -and $_.IPAddress -notlike '169.254*' } |
    Select-Object -First 1 -ExpandProperty IPAddress
if (-not $ip) {
    $ip = Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
        Where-Object { $_.IPAddress -notlike '127.*' -and $_.IPAddress -notlike '169.254*' -and $_.InterfaceAlias -notmatch 'vEthernet|Loopback' } |
        Select-Object -First 1 -ExpandProperty IPAddress
}

Write-Host ''
Write-Host "Backend folder : $backend"
if ($ip) {
    Write-Host "Phone address  : http://${ip}:$Port   (use this as API_BASE_URL)" -ForegroundColor Green
} else {
    Write-Host 'Could not find a Wi-Fi IP address. Is Wi-Fi connected?' -ForegroundColor Yellow
}
Write-Host "Check from the phone's browser: http://${ip}:$Port/  should say 'backend is running'."
Write-Host ''

if (-not $env:FFMPEG_PATH -or -not $env:FFPROBE_PATH) {
    Write-Host 'Note: FFMPEG_PATH / FFPROBE_PATH are not set; upload and export will not work.' -ForegroundColor Yellow
}

Set-Location $backend
python -m uvicorn main:app --host 0.0.0.0 --port $Port
