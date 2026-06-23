# build_release.ps1
# Builds release artifacts and collects them into the top-level "release" folder:
#   - Windows installer:  ClipSync-Setup-<version>.exe
#   - Android APK:        ClipSync-<version>.apk
#
# Usage:
#   powershell -ExecutionPolicy Bypass -File scripts\build_release.ps1
#   powershell -ExecutionPolicy Bypass -File scripts\build_release.ps1 -Target android
#   powershell -ExecutionPolicy Bypass -File scripts\build_release.ps1 -Target windows -Iscc "C:\Path\To\ISCC.exe"
#
# Requirements:
#   - Flutter SDK (Windows desktop + Android toolchain as needed)
#   - Visual Studio "Desktop development with C++" workload (Windows build)
#   - Inno Setup 6 (Windows installer)
#   - Android SDK + a configured JDK (Android build)

param(
    [ValidateSet("all", "windows", "android")]
    [string]$Target = "all",
    [string]$Iscc = ""
)

$ErrorActionPreference = "Stop"

$root = Split-Path $PSScriptRoot -Parent
Set-Location $root

# Read the version name (before the "+build") from pubspec.yaml.
$versionLine = Get-Content "pubspec.yaml" | Where-Object { $_ -match "^version:" } | Select-Object -First 1
if (-not $versionLine) { throw "Could not find 'version:' in pubspec.yaml" }
$version = ($versionLine -replace "version:\s*", "").Trim().Split("+")[0]
Write-Host "==> ClipSync release $version" -ForegroundColor Cyan

$releaseDir = Join-Path $root "release"
New-Item -ItemType Directory -Force -Path $releaseDir | Out-Null

if ($Target -eq "all" -or $Target -eq "android") {
    Write-Host "==> Building Android APK..." -ForegroundColor Cyan
    flutter build apk --release
    if ($LASTEXITCODE -ne 0) { throw "Android build failed with exit code $LASTEXITCODE" }

    $apk = "build\app\outputs\flutter-apk\app-release.apk"
    if (-not (Test-Path $apk)) { throw "APK not found at $apk" }
    Copy-Item $apk (Join-Path $releaseDir "ClipSync-$version.apk") -Force
}

if ($Target -eq "all" -or $Target -eq "windows") {
    Write-Host "==> Building Windows installer..." -ForegroundColor Cyan
    & (Join-Path $PSScriptRoot "build_installer.ps1") -Iscc $Iscc

    $exe = Get-ChildItem "installer\Output\ClipSync-Setup-*.exe" |
        Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if (-not $exe) { throw "Installer not found in installer\Output" }
    Copy-Item $exe.FullName (Join-Path $releaseDir $exe.Name) -Force
}

Write-Host "==> Release artifacts in $releaseDir :" -ForegroundColor Green
Get-ChildItem $releaseDir |
    Select-Object Name, @{ Name = "Size(MB)"; Expression = { [math]::Round($_.Length / 1MB, 2) } } |
    Format-Table -AutoSize
