<#
.SYNOPSIS
    Builds dist\Speed-Trap-v<version>.zip from this repository (version from scripts\speed_trap.luau).
.PARAMETER Sync
    First copy the mod's current files from a VODKA scripts folder into this repository.
.PARAMETER From
    The VODKA scripts folder to sync from. Default: %LOCALAPPDATA%\VODKA\scripts.
#>
param(
    [switch]$Sync,
    [string]$From = (Join-Path $env:LOCALAPPDATA 'VODKA\scripts')
)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$scripts = Join-Path $root 'scripts'

if ($Sync) {
    Copy-Item (Join-Path $From 'speed_trap.luau') $scripts -Force
    Copy-Item (Join-Path $From 'lib\speed_trap_*.luau') (Join-Path $scripts 'lib') -Force
    Copy-Item (Join-Path $From 'speed_trap\*') (Join-Path $scripts 'speed_trap') -Force
    Write-Host "Synced from $From"
}

$version = (Select-String -Path (Join-Path $scripts 'speed_trap.luau') -Pattern 'local VERSION = "([^"]+)"').Matches[0].Groups[1].Value
$name = "Speed-Trap-v$version"
$dist = Join-Path $root 'dist'
$stage = Join-Path $dist $name
if (Test-Path $stage) { Remove-Item $stage -Recurse -Force }
New-Item -ItemType Directory -Force $stage | Out-Null

foreach ($item in 'scripts', 'README.md', 'CHANGELOG.md', 'LICENSE', 'NOTICE.md', 'Install.ps1', 'Install.cmd') {
    Copy-Item (Join-Path $root $item) $stage -Recurse -Force
}
$zip = Join-Path $dist "$name.zip"
if (Test-Path $zip) { Remove-Item $zip -Force }
Compress-Archive -Path (Join-Path $stage '*') -DestinationPath $zip
Remove-Item $stage -Recurse -Force

$hash = (Get-FileHash $zip -Algorithm SHA256).Hash.ToLower()
"$hash  $name.zip" | Set-Content -Encoding ascii (Join-Path $dist "$name.zip.sha256")
Write-Host "Built $zip"
Write-Host "SHA-256 $hash"
