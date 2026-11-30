
<#
.SYNOPSIS
    InventorySystem Installer
#>

[CmdletBinding()]
param()

$ErrorActionPreference = "Stop"


$RepoUrl = "https://github.com/Haklyne-dev/InventorySystem.git"

$AppDir = "$env:LOCALAPPDATA\InventorySystem"
$RepoDir = "$AppDir\repo"
$VenvDir = "$AppDir\venv"

$BinDir = "$env:LOCALAPPDATA\Microsoft\WindowsApps"

$ComposeFile = "$RepoDir\docker-compose.yml"
$EnvFile = "$AppDir\.env"

Write-Host "InventorySystem Installer"
Write-Host ""

Write-Host "Installing to: $AppDir"

New-Item -ItemType Directory -Force -Path $AppDir | Out-Null

Write-Host "`nChecking prerequisites..."

if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    throw "Git is not installed or unavailable."
}

if (-not (Get-Command python -ErrorAction SilentlyContinue)) {
    throw "Python is not installed or unavailable."
}

if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
    throw "Docker Desktop is not installed. Please install it first."
}

Write-Host "Checking Docker..."

docker info | Out-Null

if ($LASTEXITCODE -ne 0) {
    throw "Docker is not running. Please start Docker Desktop."
}

docker compose version | Out-Null

if ($LASTEXITCODE -ne 0) {
    throw "Docker Compose is unavailable."
}

Write-Host "Prerequisites verified." -ForegroundColor Green

Write-Host "`nPulling latest version..."

if (Test-Path "$RepoDir\.git") {

    Write-Host "Existing repository found. Fetching updates..."

    git -C $RepoDir fetch --tags --all --quiet

    if ($LASTEXITCODE -ne 0) {
        throw "Failed to fetch repository updates."
    }

} else {

    Write-Host "Cloning repository..."

    git clone $RepoUrl $RepoDir

    if ($LASTEXITCODE -ne 0) {
        throw "Failed to clone repository."
    }
}

$LatestTag = git -C $RepoDir tag --sort=-v:refname |
    Select-Object -First 1

if ($LatestTag) {

    Write-Host "Tag found. Checking out: $LatestTag"

    git -C $RepoDir checkout $LatestTag

} else {

    Write-Host "No tags found. Falling back to main..."

    git -C $RepoDir checkout main
}

if ($LASTEXITCODE -ne 0) {
    throw "Failed to check out repository version."
}

if (-not (Test-Path $ComposeFile)) {
    throw "Docker Compose file not found: $ComposeFile"
}

Write-Host "`nConfiguring PostgreSQL..."

# Load existing configuration if available
$EnvLines = @()

if (Test-Path $EnvFile) {

    Write-Host "Existing configuration found. Preserving settings."

    $EnvLines = @(Get-Content $EnvFile)

} else {

    Write-Host "Creating new database configuration."
}

# Find an existing environment variable
function Find-EnvVariable {
    param([string]$Name)

    for ($i = 0; $i -lt $EnvLines.Count; $i++) {

        if ($EnvLines[$i] -match "^\s*$([regex]::Escape($Name))\s*=") {
            return $i
        }
    }

    return -1
}

# Set a default only if a variable is missing
function Set-EnvDefault {
    param(
        [string]$Name,
        [string]$Value
    )

    if ((Find-EnvVariable $Name) -eq -1) {
        $script:EnvLines += "$Name=$Value"
    }
}

$PasswordIndex = Find-EnvVariable "POSTGRES_PASSWORD"

if ($PasswordIndex -eq -1 -or
    $EnvLines[$PasswordIndex] -match '^\s*POSTGRES_PASSWORD\s*=\s*$') {

    Write-Host ""
    Write-Host "PostgreSQL requires a database password."

    $SecurePassword = Read-Host "Enter PostgreSQL password" -AsSecureString
    $ConfirmPassword = Read-Host "Confirm PostgreSQL password" -AsSecureString

    if ($SecurePassword.Length -eq 0) {
        $SecurePassword.Dispose()
        $ConfirmPassword.Dispose()
        throw "Password cannot be empty."
    }

    $BSTR = [Runtime.InteropServices.Marshal]::SecureStringToBSTR(
        $SecurePassword
    )

    $ConfirmBSTR = [Runtime.InteropServices.Marshal]::SecureStringToBSTR(
        $ConfirmPassword
    )

    try {

        $Password = [Runtime.InteropServices.Marshal]::PtrToStringBSTR(
            $BSTR
        )

        $ConfirmedPassword = [Runtime.InteropServices.Marshal]::PtrToStringBSTR(
            $ConfirmBSTR
        )

        if ($Password -cne $ConfirmedPassword) {
            throw "Passwords do not match. Please run the installer again."
        }

        # Escape characters for dotenv and Docker Compose
        $EscapedPassword = $Password.Replace('\', '\\').Replace("'", "\'")

        $PasswordLine = "POSTGRES_PASSWORD='$EscapedPassword'"

        if ($PasswordIndex -eq -1) {
            $EnvLines += $PasswordLine
        } else {
            $EnvLines[$PasswordIndex] = $PasswordLine
        }

        Write-Host "Password verified successfully." -ForegroundColor Green

    }
    finally {

        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($BSTR)
        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ConfirmBSTR)

        $Password = $null
        $ConfirmedPassword = $null
        $EscapedPassword = $null

        $SecurePassword.Dispose()
        $ConfirmPassword.Dispose()
    }

} else {

    Write-Host "Existing PostgreSQL password found. Reusing it."
}

Set-EnvDefault "POSTGRES_USER" "user"
Set-EnvDefault "POSTGRES_HOST" "localhost"
Set-EnvDefault "POSTGRES_PORT" "5432"
Set-EnvDefault "POSTGRES_DB" "robotics_db"

$EnvContent = $EnvLines -join "`n"

[System.IO.File]::WriteAllText(
    $EnvFile,
    $EnvContent + "`n",
    [System.Text.UTF8Encoding]::new($false)
)

# Restrict access to the configuration file
$Identity = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name

icacls $EnvFile /inheritance:r /grant:r "${Identity}:(R,W)" | Out-Null

if ($LASTEXITCODE -ne 0) {
    throw "Failed to configure permissions on .env."
}

Write-Host "Database configuration saved." -ForegroundColor Green

Write-Host "`nStarting PostgreSQL..."

docker compose `
    --project-directory $RepoDir `
    --env-file $EnvFile `
    -f $ComposeFile `
    up -d

if ($LASTEXITCODE -ne 0) {
    throw "Failed to start PostgreSQL container."
}

Write-Host "PostgreSQL started successfully." -ForegroundColor Green

Write-Host "`nSetting up Python virtual environment..."

if (-not (Test-Path "$VenvDir\Scripts\python.exe")) {

    python -m venv $VenvDir

    if ($LASTEXITCODE -ne 0) {
        throw "Failed to create Python virtual environment."
    }

} else {

    Write-Host "Existing virtual environment found."
}

$VenvPython = "$VenvDir\Scripts\python.exe"

Write-Host "`nInstalling Python dependencies..."

& $VenvPython -m pip install --upgrade pip

if ($LASTEXITCODE -ne 0) {
    throw "Failed to upgrade pip."
}

& $VenvPython -m pip install -r "$RepoDir\requirements.txt"

if ($LASTEXITCODE -ne 0) {
    throw "Failed to install Python dependencies."
}

# Ensure python-dotenv is available
& $VenvPython -m pip install python-dotenv

if ($LASTEXITCODE -ne 0) {
    throw "Failed to install python-dotenv."
}

Write-Host "`nCreating launcher..."

if (-not (Test-Path $BinDir)) {
    New-Item -ItemType Directory -Force -Path $BinDir | Out-Null
}

Copy-Item `
    "$RepoDir\scripts\launcher.cmd" `
    "$BinDir\InventorySystem.cmd" `
    -Force

Write-Host ""
Write-Host "Installation completed successfully!" -ForegroundColor Green
Write-Host ""

Write-Host "Version: $LatestTag"
Write-Host "Install: $AppDir"
Write-Host "Database: robotics_db"
Write-Host "PostgreSQL: Running in Docker"
Write-Host ""

Write-Host "Start the server by running:"
Write-Host "InventorySystem"
Write-Host ""
