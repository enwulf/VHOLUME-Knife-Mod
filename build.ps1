# Builds the mod: .\build.ps1 [scripts|assets|dist], everything without an argument.
# VHOLUME_DIR and UNREAL_DIR override the folders of the game and the engine.
param([ValidateSet('all', 'scripts', 'assets', 'dist')] [string] $Step = 'all')

$ErrorActionPreference = 'Stop'
$steamApp = '4131730'
$build = "$PSScriptRoot\build"
$files = "$PSScriptRoot\installer\files"
$pak = "$files\VholumeKnife_P.pak"

function Get-RegistryValue([string] $key, [string] $name) {
    (Get-ItemProperty $key -ErrorAction SilentlyContinue).$name
}

function Select-Folder([string] $name, [string[]] $folders) {
    $folder = $folders | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -First 1
    if (-not $folder) { throw "$name is not found" }
    $folder
}

function Invoke-Tool([string] $program) {
    & $program @args
    if ($LASTEXITCODE) { throw "$program failed with code $LASTEXITCODE" }
}

function Clear-Folder([string] $folder) {
    if (Test-Path -LiteralPath $folder) { Remove-Item -LiteralPath $folder -Recurse -Force }
    New-Item -ItemType Directory $folder | Out-Null
}

# Only the game can compile scripts, and it overwrites its own script file, so this runs in a copy.
function Build-Scripts {
    $game = Select-Folder 'VHOLUME' $env:VHOLUME_DIR,
        (Get-RegistryValue "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Steam App $steamApp" 'InstallLocation')
    $copy = "$build\compiler"
    $binaries = "$copy\VHOLUME\Binaries\Win64"
    $scripts = "$copy\VHOLUME\Script"
    $compiled = "$scripts\PrecompiledScript.Cache"

    New-Item -ItemType Directory -Force $binaries, $scripts | Out-Null
    foreach ($folder in 'Engine', 'VHOLUME\Content', 'VHOLUME\Plugins') {
        if (-not (Test-Path -LiteralPath "$copy\$folder")) {
            New-Item -ItemType Junction "$copy\$folder" -Value "$game\$folder" | Out-Null
        }
    }
    Get-ChildItem -LiteralPath "$game\VHOLUME\Binaries\Win64" -File |
        Where-Object { $_.Name -notin 'dsound.dll', 'dwmapi.dll' -and $_.Extension -ne '.pdb' } |
        Copy-Item -Destination $binaries
    Copy-Item "$game\VHOLUME\Script\Binds.Cache*" $scripts
    Set-Content "$binaries\steam_appid.txt" $steamApp
    Clear-Folder "$scripts\VholumeKnife"
    Copy-Item "$PSScriptRoot\script\VholumeKnife\*.as" "$scripts\VholumeKnife"
    if (Test-Path -LiteralPath $compiled) { Remove-Item -LiteralPath $compiled }

    # Without -unattended the game shows compile errors in a window and waits.
    $exe = "$binaries\VHOLUME-Win64-Shipping.exe"
    $flags = '-as-generate-precompiled-data', '-nosplash', '-nosound', '-windowed', '-ResX=640', '-ResY=360'
    & $exe @flags -unattended | Out-Null
    if (-not (Test-Path -LiteralPath $compiled)) {
        Write-Host "The scripts don't compile, see the window of the game. Close it to continue."
        & $exe @flags | Out-Null
        throw "The scripts don't compile"
    }
    Copy-Item -LiteralPath $compiled "$files\VholumeKnife.cache"
}

function Build-Assets {
    $engine = Select-Folder 'Unreal Engine 5.4' $env:UNREAL_DIR,
        (Get-RegistryValue 'HKLM:\SOFTWARE\EpicGames\Unreal Engine\5.4' 'InstalledDirectory'),
        (Get-RegistryValue 'HKCU:\SOFTWARE\Epic Games\Unreal Engine\Builds' '5.4')
    $tools = "$engine\Engine\Binaries\Win64"
    $content = "$PSScriptRoot\unreal\Content\VholumeKnife"
    $cooked = "$PSScriptRoot\unreal\Saved\Cooked\Windows\VHOLUME\Content\VholumeKnife"

    Clear-Folder $cooked
    Invoke-Tool "$tools\UnrealEditor-Cmd.exe" "$PSScriptRoot\unreal\VHOLUME.uproject" '-run=Cook' '-TargetPlatform=Windows' `
        "-CookDir=$content" '-unattended' '-nop4' '-NoSound' '-NoSplash'
    foreach ($asset in Get-ChildItem -LiteralPath $content -File) {
        if (-not (Test-Path -LiteralPath "$cooked\$($asset.Name)")) { throw "$($asset.Name) was not cooked" }
    }
    New-Item -ItemType Directory -Force $build | Out-Null
    Get-ChildItem -LiteralPath $cooked -File |
        ForEach-Object { "`"$($_.FullName)`" `"../../../VHOLUME/Content/VholumeKnife/$($_.Name)`"" } |
        Set-Content "$build\pak.txt" -Encoding UTF8
    Invoke-Tool "$tools\UnrealPak.exe" $pak "-Create=$build\pak.txt"
}

function Build-Archive {
    if (-not (Test-Path -LiteralPath $pak)) { throw 'Build the assets first' }
    New-Item -ItemType Directory -Force $build | Out-Null
    $archive = "$build\VHOLUME-Knife-Mod.zip"
    Invoke-Tool "$env:SystemRoot\System32\tar.exe" -C "$PSScriptRoot\installer" -acf $archive INSTALL.cmd files
    $archive
}

if ($Step -in 'all', 'scripts') { Build-Scripts }
if ($Step -in 'all', 'assets') { Build-Assets }
if ($Step -in 'all', 'dist') { Build-Archive }
