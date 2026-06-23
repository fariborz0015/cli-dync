# build_installer.ps1
# One-command build: compiles the Flutter Windows release and packages it into
# a single ClipSync-Setup-<version>.exe installer using Inno Setup.
#
# Usage:
#   powershell -ExecutionPolicy Bypass -File scripts\build_installer.ps1
#   powershell -ExecutionPolicy Bypass -File scripts\build_installer.ps1 -Iscc "C:\Path\To\ISCC.exe"
#
# Requirements:
#   - Flutter SDK with Windows desktop enabled
#   - Visual Studio with the "Desktop development with C++" workload
#   - Inno Setup 6 (https://jrsoftware.org/isdl.php)

param(
    [string]$Iscc = ""
)

$ErrorActionPreference = "Stop"

# Resolve repository root (parent of the scripts folder).
$root = Split-Path $PSScriptRoot -Parent
Set-Location $root

Write-Host "==> Building Flutter Windows release..." -ForegroundColor Cyan
flutter build windows --release
if ($LASTEXITCODE -ne 0) {
    throw "flutter build failed with exit code $LASTEXITCODE"
}

# Locate ISCC.exe (the Inno Setup command-line compiler).
if (-not $Iscc) {
    $candidates = @(
        "C:\Program Files (x86)\Inno Setup 6\ISCC.exe",
        "C:\Program Files\Inno Setup 6\ISCC.exe"
    )
    foreach ($c in $candidates) {
        if (Test-Path $c) { $Iscc = $c; break }
    }
    if (-not $Iscc) {
        $cmd = Get-Command ISCC.exe -ErrorAction SilentlyContinue
        if ($cmd) { $Iscc = $cmd.Source }
    }
}

if (-not $Iscc -or -not (Test-Path $Iscc)) {
    throw "Inno Setup compiler (ISCC.exe) not found. Install Inno Setup 6 or pass -Iscc <path to ISCC.exe>."
}

Write-Host "==> Compiling installer with: $Iscc" -ForegroundColor Cyan
& $Iscc "installer\setup.iss"
if ($LASTEXITCODE -ne 0) {
    throw "Inno Setup compilation failed with exit code $LASTEXITCODE"
}

$output = Join-Path $root "installer\Output"
Write-Host "==> Done. Installer written to: $output" -ForegroundColor Green
Get-ChildItem $output -Filter *.exe | Select-Object Name, Length
