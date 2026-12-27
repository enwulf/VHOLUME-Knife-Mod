# Checks the installer on a stand-in game folder with the script file of the installed game.
$ErrorActionPreference = 'Stop'
$files = "$PSScriptRoot\installer\files"
$installed = $env:VHOLUME_DIR
if (-not $installed) {
    $installed = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Steam App 4131730').InstallLocation
}
# The backup exists when the knife is installed.
$original = "$installed\VHOLUME\Script\VholumeKnife.original", "$installed\VHOLUME\Script\PrecompiledScript.Cache" |
    Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1

$game = "$env:TEMP\vholume knife test (x86)"
$scripts = "$game\VHOLUME\Script\PrecompiledScript.Cache"
$backup = "$game\VHOLUME\Script\VholumeKnife.original"
$pak = "$game\VHOLUME\Content\Paks\VholumeKnife_P.pak"
$dll = "$game\VHOLUME\Binaries\Win64\dsound.dll"
$lua = "$game\VHOLUME\Binaries\Win64\ue4ss\Mods\VholumeKnife\enabled.txt"

function New-Game {
    if (Test-Path -LiteralPath $game) { Remove-Item -LiteralPath $game -Recurse -Force }
    New-Item -ItemType Directory (Split-Path $scripts), (Split-Path $pak), (Split-Path $lua) | Out-Null
    Copy-Item -LiteralPath $original $scripts
}

function Invoke-Installer([string] $action, [string] $folder = $game) {
    powershell -NoProfile -ExecutionPolicy Bypass -File "$files\Knife.ps1" $action -Game $folder | Out-Null
    $LASTEXITCODE -eq 0
}

function Get-Hash([string] $file) { (Get-FileHash -LiteralPath $file).Hash }

function Assert([string] $name, [bool] $passed) {
    if (-not $passed) { throw "FAILED: $name" }
    Write-Host "ok  $name"
}

# The package may be missing in a clean clone.
if (-not (Test-Path -LiteralPath "$files\VholumeKnife_P.pak")) { Set-Content "$files\VholumeKnife_P.pak" 'test' }
$clean = Get-Hash $original

try {
    New-Game
    Assert 'installs' ((Invoke-Installer Install) -and (Test-Path -LiteralPath $pak))
    $merged = Get-Hash $scripts
    Assert 'changes the scripts and keeps the original' ($merged -ne $clean -and (Get-Hash $backup) -eq $clean)
    Assert 'installs twice' ((Invoke-Installer Install) -and (Get-Hash $scripts) -eq $merged)
    Copy-Item -LiteralPath $original $scripts
    Assert 'repairs after a game update' ((Invoke-Installer Install) -and (Get-Hash $scripts) -eq $merged)
    Assert 'uninstalls' ((Invoke-Installer Uninstall) -and (Get-Hash $scripts) -eq $clean)
    Assert 'leaves nothing behind' (-not (Test-Path -LiteralPath $pak) -and @(Get-ChildItem (Split-Path $scripts)).Count -eq 1)
    Assert 'uninstalls twice' ((Invoke-Installer Uninstall) -and (Get-Hash $scripts) -eq $clean)
    Assert 'accepts the inner folder' ((Invoke-Installer Install "$game\VHOLUME") -and (Get-Hash $scripts) -eq $merged)
    Assert 'refuses other folders' (-not (Invoke-Installer Install $env:SystemRoot))

    New-Game
    Set-Content $dll 'loader of VholumeKnife'
    Set-Content $lua ''
    Assert 'replaces old versions' ((Invoke-Installer Install) -and -not (Test-Path $dll) -and -not (Test-Path $lua))
    Set-Content $dll 'something else'
    Assert 'keeps DLLs of other mods' ((Invoke-Installer Install) -and (Test-Path $dll))

    Copy-Item -LiteralPath "$files\VholumeKnife.cache" $backup
    Assert 'refuses a wrong backup' (-not (Invoke-Installer Install) -and -not (Invoke-Installer Uninstall))
    Assert 'keeps the scripts then' ((Get-Hash $scripts) -eq $merged)

    New-Game
    [IO.File]::WriteAllBytes($scripts, [IO.File]::ReadAllBytes($original)[0..99999])
    $broken = Get-Hash $scripts
    Assert 'refuses broken scripts' (-not (Invoke-Installer Install))
    Assert 'keeps broken scripts' ((Get-Hash $scripts) -eq $broken -and -not (Test-Path -LiteralPath $pak))
} finally {
    Remove-Item -LiteralPath $game -Recurse -Force
}
