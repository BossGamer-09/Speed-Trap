<#
.SYNOPSIS
    Installs, updates or removes Speed Trap in a VODKA (VISE) game folder.
.PARAMETER GameDir
    The VODKA folder (the one with vise_core.dll and scripts\). Default: %LOCALAPPDATA%\VODKA.
.PARAMETER Uninstall
    Remove Speed Trap's files instead of installing them.
#>
param(
    [string]$GameDir = (Join-Path $env:LOCALAPPDATA 'VODKA'),
    [switch]$Uninstall
)
$ErrorActionPreference = 'Stop'
$source = Join-Path $PSScriptRoot 'scripts'

function Write-Step($text) { Write-Host "  $text" }

if (-not (Test-Path (Join-Path $GameDir 'vise_core.dll'))) {
    Write-Host "VODKA with VISE was not found in: $GameDir" -ForegroundColor Red
    Write-Host 'Run again with -GameDir "<your VODKA folder>".'
    exit 1
}
$scripts = Join-Path $GameDir 'scripts'
$lib = Join-Path $scripts 'lib'

if ($Uninstall) {
    Write-Host "Removing Speed Trap from $scripts"
    $targets = @(Join-Path $scripts 'speed_trap.luau') + @(Get-ChildItem $lib -Filter 'speed_trap_*.luau' -ErrorAction SilentlyContinue | ForEach-Object FullName)
    foreach ($t in $targets) {
        if (Test-Path $t) { Remove-Item $t -Force; Write-Step "removed $(Split-Path $t -Leaf)" }
    }
    $assets = Join-Path $scripts 'speed_trap'
    if (Test-Path $assets) { Remove-Item $assets -Recurse -Force; Write-Step 'removed speed_trap\' }
    Write-Host 'Done. Settings saved by VISE stay in its storage; they are ignored without the mod.' -ForegroundColor Green
    exit 0
}

if (-not (Test-Path (Join-Path $source 'speed_trap.luau'))) {
    Write-Host "The scripts folder is missing next to Install.ps1 ($source). Extract the whole zip first." -ForegroundColor Red
    exit 1
}

Write-Host "Installing Speed Trap into $scripts"
New-Item -ItemType Directory -Force $lib | Out-Null
New-Item -ItemType Directory -Force (Join-Path $scripts 'speed_trap') | Out-Null

# Keep the player's edited config.
$cfgNew = Join-Path $source 'lib\speed_trap_config.luau'
$cfgOld = Join-Path $lib 'speed_trap_config.luau'
if ((Test-Path $cfgOld) -and ((Get-FileHash $cfgOld).Hash -ne (Get-FileHash $cfgNew).Hash)) {
    Copy-Item $cfgOld "$cfgOld.bak" -Force
    Write-Step 'your old speed_trap_config.luau was saved as speed_trap_config.luau.bak'
}

Copy-Item (Join-Path $source 'speed_trap.luau') $scripts -Force
Write-Step 'speed_trap.luau'
Get-ChildItem (Join-Path $source 'lib') -Filter 'speed_trap_*.luau' | ForEach-Object {
    Copy-Item $_.FullName $lib -Force
    Write-Step "lib\$($_.Name)"
}
Get-ChildItem (Join-Path $source 'speed_trap') | ForEach-Object {
    Copy-Item $_.FullName (Join-Path $scripts 'speed_trap') -Force
    Write-Step "speed_trap\$($_.Name)"
}

$version = (Select-String -Path (Join-Path $scripts 'speed_trap.luau') -Pattern 'local VERSION = "([^"]+)"').Matches[0].Groups[1].Value
Write-Host "Speed Trap $version installed. Start the game; vise.log should show '[SpeedTrap] Speed Trap $version loaded'." -ForegroundColor Green
