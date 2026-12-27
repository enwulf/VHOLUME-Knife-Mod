# Adds the knife to VHOLUME or removes it. Opens a window when started without an action.
param(
    [ValidateSet('Install', 'Uninstall')] [string] $Action,
    [string] $Game
)

$ErrorActionPreference = 'Stop'
$steamApp = '4131730'
function Find-Game {
    $steam = (Get-ItemProperty 'HKCU:\Software\Valve\Steam' -ErrorAction SilentlyContinue).SteamPath
    if ($steam) {
        foreach ($line in Get-Content -LiteralPath "$steam\steamapps\libraryfolders.vdf" -Encoding UTF8 -ErrorAction SilentlyContinue) {
            if ($line -notmatch '"path"\s+"(.+)"') { continue }
            $apps = ($Matches[1] -replace '\\\\', '\') + '\steamapps'
            $manifest = "$apps\appmanifest_$steamApp.acf"
            if ((Test-Path -LiteralPath $manifest) -and (Get-Content -LiteralPath $manifest -Raw) -match '"installdir"\s+"(.+?)"') {
                return "$apps\common\$($Matches[1])"
            }
        }
    }
}

function Set-Game([string] $path) {
    # The folder of the same name inside the game's folder is easy to choose by mistake.
    if (Test-Path -LiteralPath "$path\Script\PrecompiledScript.Cache") { $path = Split-Path $path }
    $script:Game = $path
    $script:binaries = "$path\VHOLUME\Binaries\Win64"
    $script:loader = "$binaries\dsound.dll"
    $script:folder = "$path\VHOLUME\Script"
    $script:scripts = "$folder\PrecompiledScript.Cache"
    $script:backup = "$folder\VholumeKnife.original"
    $script:pak = "$path\VHOLUME\Content\Paks\VholumeKnife_P.pak"
}

function Test-Game { [bool] $Game -and (Test-Path -LiteralPath $scripts) }

function Test-Running {
    [bool] (Get-Process 'VHOLUME-Win64-Shipping' -ErrorAction SilentlyContinue | Where-Object { $_.Path -like "$Game\*" })
}

function Test-OldLoader {
    (Test-Path -LiteralPath $loader) -and
        [Text.Encoding]::ASCII.GetString([IO.File]::ReadAllBytes($loader)).Contains('VholumeKnife')
}

# Missing, Lost (a game update brought the original scripts back), Outdated or Installed.
function Get-KnifeState {
    if (-not [KnifeMerge]::HasKnife($scripts)) {
        if (Test-Path -LiteralPath $backup) { return 'Lost' }
        return 'Missing'
    }
    $current = -not (Test-OldLoader) -and (Test-Path -LiteralPath $pak) -and (Test-Path -LiteralPath $backup) -and
        (Get-FileHash -LiteralPath $pak).Hash -eq (Get-FileHash -LiteralPath "$PSScriptRoot\VholumeKnife_P.pak").Hash -and
        [KnifeMerge]::IsMergeOf($backup, $knife, $scripts)
    if ($current) { 'Installed' } else { 'Outdated' }
}

# Leaves the game's own scripts in $backup, whatever state the script file is in.
function Save-Original {
    if (-not [KnifeMerge]::HasKnife($scripts)) {
        Copy-Item -LiteralPath $scripts $backup -Force
    } elseif (-not (Test-Path -LiteralPath $backup) -or -not [KnifeMerge]::IsBackupOf($backup, $scripts)) {
        throw 'Another mod was installed after the knife. Verify the game files in Steam and try again.'
    }
}

# Version 1 was loaded by UE4SS, version 2.0 by its own dsound.dll.
function Remove-OldVersions {
    if (Test-OldLoader) { Remove-Item -LiteralPath $loader }
    foreach ($file in "$folder\VholumeKnife.state", "$folder\VholumeKnife.error.txt", "$binaries\ue4ss\Mods\VholumeKnife\enabled.txt") {
        if (Test-Path -LiteralPath $file) { Remove-Item -LiteralPath $file }
    }
}

function Install-Knife {
    Save-Original
    [IO.File]::WriteAllBytes("$scripts.tmp", [KnifeMerge]::Merge($backup, $knife))
    Remove-OldVersions
    Copy-Item -LiteralPath "$PSScriptRoot\VholumeKnife_P.pak" $pak -Force
    Move-Item -LiteralPath "$scripts.tmp" $scripts -Force
}

function Uninstall-Knife {
    Save-Original
    Remove-OldVersions
    Move-Item -LiteralPath $backup $scripts -Force
    if (Test-Path -LiteralPath $pak) { Remove-Item -LiteralPath $pak }
}

function Select-GameFolder($window) {
    $dialog = New-Object Windows.Forms.FolderBrowserDialog -Property @{
        Description = 'Choose the VHOLUME folder'
        SelectedPath = $Game
        ShowNewFolderButton = $false
    }
    $owner = New-Object Windows.Forms.NativeWindow
    $owner.AssignHandle((New-Object Windows.Interop.WindowInteropHelper $window).Handle)
    try { if ($dialog.ShowDialog($owner) -eq 'OK') { Set-Game $dialog.SelectedPath } }
    finally { $owner.ReleaseHandle() }
}

function Show-Window {
    $window = [Windows.Markup.XamlReader]::Parse([IO.File]::ReadAllText("$PSScriptRoot\Window.xaml"))
    $mark, $status, $hint, $path, $change, $install, $uninstall =
        'Mark', 'Status', 'Hint', 'Path', 'Change', 'Install', 'Uninstall' | ForEach-Object { $window.FindName($_) }
    $window.FindName('Banner').Source = [Windows.Media.Imaging.BitmapFrame]::Create([Uri] "$PSScriptRoot\Banner.jpg")
    $view = @{ Running = $false }

    $write = {
        param([bool] $good, [string] $title, [string] $text)
        $mark.Text = if ($good) { [char] 0x2714 } else { [char] 0x2716 }
        $mark.Foreground = if ($good) { '#5CC96B' } else { '#E5534B' }
        $status.Text = $title
        $hint.Text = $text
    }
    $fail = { param($problem) & $write $false 'Failed' $problem.Exception.GetBaseException().Message }
    $refresh = {
        $path.Text = $path.ToolTip = $Game
        $install.Visibility = 'Visible'
        $uninstall.Visibility = 'Collapsed'
        $install.IsEnabled = $uninstall.IsEnabled = $false
        $view.Running = Test-Running
        if (-not (Test-Game)) {
            & $write $false 'Game not found' 'Press Change and choose the VHOLUME folder.'
            return
        }
        try { $state = Get-KnifeState } catch { & $fail $_; return }
        switch ($state) {
            'Missing' { & $write $false 'Not installed' 'Press Install to add the knife.' }
            'Lost' { & $write $false 'Not installed' 'A game update removed the knife. Press Install to add it again.' }
            'Outdated' { & $write $false 'Old version' 'Press Install to update.' }
            'Installed' { & $write $true 'Installed' 'Press F7 in a level to open the menu.' }
        }
        if ($view.Running) {
            $hint.Text = if ($state -eq 'Installed') { 'Close the game to uninstall.' } else { 'Close the game to continue.' }
        } elseif (Test-Path -LiteralPath "$binaries\dwmapi.dll") {
            $hint.Text = 'You have UE4SS. The game does not submit runs with it.'
        }
        if ($state -eq 'Installed') { $install.Visibility = 'Collapsed' }
        if ($state -in 'Installed', 'Outdated') { $uninstall.Visibility = 'Visible' }
        $install.IsEnabled = $uninstall.IsEnabled = -not $view.Running
    }
    $timer = New-Object Windows.Threading.DispatcherTimer -Property @{ Interval = [TimeSpan]::FromSeconds(1) }
    $timer.Add_Tick({ if ((Test-Running) -ne $view.Running) { & $refresh } })
    $change.Add_Click({ Select-GameFolder $window; & $refresh })
    $install.Add_Click({ try { Install-Knife; & $refresh } catch { & $fail $_ } })
    $uninstall.Add_Click({ try { Uninstall-Knife; & $refresh } catch { & $fail $_ } })

    & $refresh
    $timer.Start()
    $window.ShowDialog() | Out-Null
    $timer.Stop()
}

if (-not $Action) { Add-Type -AssemblyName PresentationFramework, System.Windows.Forms }
try {
    $knife = "$PSScriptRoot\VholumeKnife.cache"
    Add-Type -Path "$PSScriptRoot\Merge.cs"
    if (-not $Game) { $Game = Find-Game }
    Set-Game $Game
    if (-not $Action) { Show-Window; return }
    if (-not (Test-Game)) { throw 'Game not found' }
    if (Test-Running) { throw 'Close the game first' }
    if ($Action -eq 'Install') { Install-Knife } else { Uninstall-Knife }
} catch {
    $message = $_.Exception.GetBaseException().Message
    if ($Action) { Write-Host $message -ForegroundColor Red }
    else { [Windows.MessageBox]::Show($message, 'VHOLUME CS 1.6 Knife Mod', 'OK', 'Error') | Out-Null }
    exit 1
}
