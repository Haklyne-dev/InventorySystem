
<#
.SYNOPSIS
    InventorySystem Uninstaller
#>

[CmdletBinding()]
param()

$ErrorActionPreference = "Stop"

$AppDir = "$env:LOCALAPPDATA\InventorySystem"
$RepoDir = "$AppDir\repo"
$BinDir = "$env:LOCALAPPDATA\Microsoft\WindowsApps"
$Launcher = "$BinDir\InventorySystem.cmd"

$ComposeFile = "$RepoDir\docker-compose.yml"
$EnvFile = "$AppDir\.env"

Write-Host "Warning: This will uninstall InventorySystem."
Write-Host "The PostgreSQL container will be removed."
Write-Host "The PostgreSQL database volume and .env file will be preserved."
Write-Host ""

$response = Read-Host "Do you want to proceed? (y/N)"

if ($response -ne 'y' -and $response -ne 'Y') {
    Write-Host "Aborted." -ForegroundColor Red
    exit 1
}

Write-Host "`nStopping PostgreSQL container..."

if (-not (Test-Path $ComposeFile)) {
    throw "Docker Compose file not found. Cannot safely remove the container."
}

if (-not (Test-Path $EnvFile)) {
    throw "Database configuration not found. Cannot safely remove the container."
}

if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
    throw "Docker is not installed or unavailable."
}

& docker compose `
    --project-directory $RepoDir `
    --env-file $EnvFile `
    -f $ComposeFile `
    down

if ($LASTEXITCODE -ne 0) {
    throw "Failed to stop PostgreSQL. No application files were removed."
}

Write-Host "PostgreSQL stopped. Database volume preserved." -ForegroundColor Green

Write-Host "`nScheduling application cleanup..."

$cleanupScript = @"
Start-Sleep -Seconds 2

Remove-Item -LiteralPath '$RepoDir' -Recurse -Force -ErrorAction SilentlyContinue
Remove-Item -LiteralPath '$AppDir\venv' -Recurse -Force -ErrorAction SilentlyContinue
Remove-Item -LiteralPath '$Launcher' -Force -ErrorAction SilentlyContinue
"@

Start-Process powershell.exe -ArgumentList @(
    "-NoProfile",
    "-WindowStyle", "Hidden",
    "-Command", $cleanupScript
)

Write-Host ""
Write-Host "InventorySystem uninstalled successfully." -ForegroundColor Green
Write-Host "Database volume preserved."
Write-Host "Configuration preserved at: $EnvFile"
