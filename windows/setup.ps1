# WSL setup, Windows part.
# Run in an elevated (admin) PowerShell:
#   irm https://raw.githubusercontent.com/enqii/wsl-setup/main/windows/setup.ps1 | iex
#
# Note: keep this file pure ASCII (Windows PowerShell 5.1 reads UTF-8 without
# a BOM as ANSI). Runs under Windows PowerShell 5.1 and PowerShell 7.

$ErrorActionPreference = 'Stop'

$RepoUrl = 'https://github.com/enqii/wsl-setup'
$Distro = 'Ubuntu'

# Add more programs here. Command = command used to detect an installation
# made outside winget (e.g. Microsoft Store).
$Packages = @(
    @{ Id = 'Microsoft.PowerShell';       Command = 'pwsh' }
    @{ Id = 'Microsoft.VisualStudioCode'; Command = 'code' }
    @{ Id = 'JanDeDobbeleer.OhMyPosh';    Command = 'oh-my-posh' }
    @{ Id = 'Microsoft.WindowsTerminal';  Command = 'wt' }
)

function Write-Step($Message) { Write-Host "==> $Message" -ForegroundColor Cyan }
function Write-Ok($Message)   { Write-Host "[ok] $Message" -ForegroundColor Green }
function Write-Warn($Message) { Write-Host "[!] $Message" -ForegroundColor Yellow }

function Update-SessionPath {
    $machine = [Environment]::GetEnvironmentVariable('Path', 'Machine')
    $user = [Environment]::GetEnvironmentVariable('Path', 'User')
    $env:Path = "$machine;$user"
}

# Runs a native program without stderr output aborting the script under
# Windows PowerShell 5.1 (ErrorActionPreference=Stop). $LASTEXITCODE is kept.
function Invoke-Quiet {
    param([Parameter(Mandatory)][string]$Exe, [string[]]$ArgList = @())
    $ErrorActionPreference = 'Continue'
    & $Exe @ArgList 2>$null
}

function Test-PackageInstalled {
    param([Parameter(Mandatory)][string]$Id, [string]$Command)
    if ($Command -and (Get-Command $Command -ErrorAction SilentlyContinue)) { return $true }
    $null = Invoke-Quiet winget @('list', '--id', $Id, '-e', '--accept-source-agreements')
    return ($LASTEXITCODE -eq 0)
}

function Install-Packages {
    foreach ($p in $Packages) {
        if (Test-PackageInstalled -Id $p.Id -Command $p.Command) {
            Write-Ok "$($p.Id) already installed - skipped"
            continue
        }
        Write-Step "Installing $($p.Id)"
        winget install --id $p.Id -e --accept-package-agreements --accept-source-agreements
        if ($LASTEXITCODE -ne 0) { throw "winget install $($p.Id) failed (exit $LASTEXITCODE)" }
    }
    Update-SessionPath
}

function Install-NerdFont {
    $file = 'MesloLGLNerdFont-Regular.ttf'
    $dirs = @("$env:WINDIR\Fonts", "$env:LOCALAPPDATA\Microsoft\Windows\Fonts")
    foreach ($d in $dirs) {
        if (Test-Path (Join-Path $d $file)) { Write-Ok 'Meslo Nerd Font already installed - skipped'; return }
    }
    Write-Step 'Installing Meslo Nerd Font'
    oh-my-posh font install meslo
    if ($LASTEXITCODE -ne 0) { throw "oh-my-posh font install failed (exit $LASTEXITCODE)" }
}

# Always runs under PowerShell 7 (its ConvertFrom-Json tolerates comments and
# returns ordered hashtables with -AsHashtable).
$TerminalMerge = {
    param([string]$Path)
    $ErrorActionPreference = 'Stop'
    $wanted = [ordered]@{
        colorScheme = 'Dimidium'
        cursorShape = 'vintage'
        font        = [ordered]@{ face = 'MesloLGL Nerd Font'; weight = 'semi-bold' }
        opacity     = 22
        useAcrylic  = $true
    }
    if (Test-Path $Path) {
        Copy-Item $Path ("$Path.bak-" + (Get-Date -Format 'yyyyMMdd-HHmmss')) -Force
        $settings = Get-Content -Raw $Path | ConvertFrom-Json -AsHashtable
        if ($null -eq $settings) { $settings = [ordered]@{} }
    } else {
        New-Item -ItemType Directory -Force (Split-Path $Path) | Out-Null
        $settings = [ordered]@{}
    }
    if (-not $settings.Contains('profiles')) { $settings['profiles'] = [ordered]@{} }
    if ($settings['profiles'] -is [array]) { $settings['profiles'] = [ordered]@{ list = $settings['profiles'] } }
    $profiles = $settings['profiles']
    if (-not $profiles.Contains('defaults')) { $profiles['defaults'] = [ordered]@{} }
    $defaults = $profiles['defaults']
    foreach ($key in $wanted.Keys) {
        if ($key -eq 'font') {
            if (-not $defaults.Contains('font')) { $defaults['font'] = [ordered]@{} }
            foreach ($f in $wanted.font.Keys) { $defaults['font'][$f] = $wanted.font[$f] }
        } else {
            $defaults[$key] = $wanted[$key]
        }
    }
    $json = $settings | ConvertTo-Json -Depth 32
    [IO.File]::WriteAllText($Path, $json, [Text.UTF8Encoding]::new($false))
}

function Get-TerminalSettingsPath {
    "$env:LOCALAPPDATA\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json"
}

function Set-TerminalDefaults {
    param([Parameter(Mandatory)][string]$Path)
    if ($PSVersionTable.PSVersion.Major -ge 7) {
        & $TerminalMerge $Path
    } else {
        pwsh -NoProfile -Command $TerminalMerge -args $Path
        if ($LASTEXITCODE -ne 0) { throw "Could not apply Windows Terminal settings" }
    }
    Write-Ok "Windows Terminal configured ($Path, backup next to it)"
}

function Get-WslDistros {
    $out = Invoke-Quiet wsl.exe @('-l', '-q')
    if ($LASTEXITCODE -ne 0) { return @() }
    # wsl.exe writes UTF-16; strip the null bytes
    @($out | ForEach-Object { ($_ -replace "`0", '').Trim() } | Where-Object { $_ })
}

# Returns 'Present', 'Installed' or 'RebootRequired'.
function Install-Ubuntu {
    if ((Get-WslDistros) -contains $Distro) {
        Write-Ok "WSL distro $Distro already present - skipped"
        return 'Present'
    }
    Write-Step "Installing WSL + $Distro"
    Write-Host '    Ubuntu will ask for a Linux user name and password.'
    Write-Host '    If you end up in an Ubuntu shell afterwards, type "exit" to continue here.' -ForegroundColor Yellow
    wsl.exe --install -d $Distro
    # 3010 = success, reboot required
    if ($LASTEXITCODE -ne 0 -and $LASTEXITCODE -ne 3010) {
        throw "wsl --install failed (exit $LASTEXITCODE). Check the output above (e.g. virtualization disabled in BIOS)."
    }
    if ((Get-WslDistros) -notcontains $Distro) {
        Write-Warn 'WSL probably needs a reboot. Please restart and run this script again.'
        return 'RebootRequired'
    }
    return 'Installed'
}

# The first start after a fresh install can leave systemd in a bad state
# ("Failed to start the systemd user session"); a WSL restart clears it.
function Restart-Wsl {
    Write-Step 'Restarting WSL once after the fresh install'
    wsl.exe --shutdown
    if ($LASTEXITCODE -ne 0) { throw "wsl --shutdown failed (exit $LASTEXITCODE)" }
}

function Invoke-LinuxSetup {
    Write-Step "Starting Linux setup in $Distro"
    $cmd = "if [ -d ~/repos/wsl-setup ]; then git -C ~/repos/wsl-setup pull --ff-only; " +
           "else git clone $RepoUrl ~/repos/wsl-setup; fi && ~/repos/wsl-setup/setup.sh"
    wsl.exe -d $Distro -- bash -lc $cmd
    if ($LASTEXITCODE -ne 0) { throw "Linux setup failed (exit $LASTEXITCODE)" }
}

function Test-Admin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    ([Security.Principal.WindowsPrincipal]$id).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Invoke-Main {
    if (-not (Test-Admin)) {
        Write-Warn 'Please start this from a PowerShell opened with "Run as administrator".'
        return
    }
    Install-Packages
    Install-NerdFont
    Set-TerminalDefaults -Path (Get-TerminalSettingsPath)
    $ubuntu = Install-Ubuntu
    if ($ubuntu -eq 'RebootRequired') { return }
    if ($ubuntu -eq 'Installed') { Restart-Wsl }
    Invoke-LinuxSetup
    Write-Ok 'Done. Restart Windows Terminal so the font and prompt take effect.'
}

if ($env:WSL_SETUP_NO_MAIN -ne '1') { Invoke-Main }
