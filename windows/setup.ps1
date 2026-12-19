# WSL setup, Windows part.
# Run in an elevated (admin) PowerShell:
#   irm https://raw.githubusercontent.com/enqii/wsl-setup/main/windows/setup.ps1 | iex
#
# Note: keep this file pure ASCII (Windows PowerShell 5.1 reads UTF-8 without
# a BOM as ANSI). Runs under Windows PowerShell 5.1 and PowerShell 7.

$ErrorActionPreference = 'Stop'

$RepoUrl = 'https://github.com/enqii/wsl-setup'
$Distro = 'Ubuntu'
$ThemeUrl = 'https://raw.githubusercontent.com/enqii/wsl-setup/main/themes/hunk.omp.json'
$OmpThemePath = "$env:USERPROFILE\.config\oh-my-posh\hunk.omp.json"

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

# Copies Source to Destination unless the bytes are identical.
# Returns $true if the file was written.
function Copy-FileIfChanged {
    param([Parameter(Mandatory)][string]$Source, [Parameter(Mandatory)][string]$Destination)
    $new = [IO.File]::ReadAllBytes($Source)
    if (Test-Path $Destination) {
        $old = [IO.File]::ReadAllBytes($Destination)
        if ([Convert]::ToBase64String($old) -eq [Convert]::ToBase64String($new)) { return $false }
    }
    New-Item -ItemType Directory -Force (Split-Path $Destination) | Out-Null
    [IO.File]::WriteAllBytes($Destination, $new)
    return $true
}

# Writes or replaces a marked block in a PowerShell profile (like bashrc_block
# on Linux). Other lines are kept; an identical block leaves the file untouched.
function Set-ProfileBlock {
    param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][string]$Name,
          [Parameter(Mandatory)][string]$Content)
    $start = "# >>> wsl-setup:$Name >>>"
    $end = "# <<< wsl-setup:$Name <<<"
    $lines = @()
    if (Test-Path $Path) { $lines = @([IO.File]::ReadAllLines($Path)) }
    $block = @($start) + @($Content -split "\r?\n") + @($end)
    $si = [Array]::IndexOf($lines, $start)
    if ($si -ge 0) {
        $ei = -1
        for ($i = $si + 1; $i -lt $lines.Count; $i++) { if ($lines[$i] -eq $end) { $ei = $i; break } }
        if ($ei -lt 0) { throw "${Path}: marker '$start' without '$end' - please fix by hand, nothing changed." }
        $new = @($lines | Select-Object -First $si) + $block + @($lines | Select-Object -Skip ($ei + 1))
    } else {
        $new = @($lines)
        if ($new.Count -gt 0 -and $new[-1] -ne '') { $new += '' }
        $new += $block
    }
    $text = ($new -join "`r`n") + "`r`n"
    if ((Test-Path $Path) -and ([IO.File]::ReadAllText($Path) -eq $text)) { return }
    New-Item -ItemType Directory -Force (Split-Path $Path) | Out-Null
    [IO.File]::WriteAllText($Path, $text, [Text.UTF8Encoding]::new($false))
}

function Get-PwshProfilePath {
    # PowerShell 7 profile, also when this script runs under Windows PowerShell 5.1
    Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'PowerShell\Microsoft.PowerShell_profile.ps1'
}

# Returns 'Written' or 'SkippedUnmanaged' (an oh-my-posh init line not managed
# by this script already exists and is left alone).
function Set-OhMyPoshProfile {
    param([Parameter(Mandatory)][string]$ProfilePath)
    if (Test-Path $ProfilePath) {
        $text = [IO.File]::ReadAllText($ProfilePath)
        if ($text -notmatch [regex]::Escape('# >>> wsl-setup:ohmyposh >>>') -and $text -match 'oh-my-posh init') {
            Write-Warn "Oh My Posh is already set up in $ProfilePath - skipped (remove that line to let this script manage it)"
            return 'SkippedUnmanaged'
        }
    }
    $content = @'
if (Get-Command oh-my-posh -ErrorAction SilentlyContinue) {
    oh-my-posh init pwsh --config "$env:USERPROFILE\.config\oh-my-posh\hunk.omp.json" | Invoke-Expression
}
'@
    Set-ProfileBlock -Path $ProfilePath -Name 'ohmyposh' -Content $content
    Write-Ok "Oh My Posh set up in $ProfilePath"
    return 'Written'
}

function Install-OhMyPoshConfig {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $tmp = [IO.Path]::GetTempFileName()
    try {
        Invoke-WebRequest -Uri $ThemeUrl -OutFile $tmp -UseBasicParsing
        if (Copy-FileIfChanged -Source $tmp -Destination $OmpThemePath) {
            Write-Ok "Theme hunk installed ($OmpThemePath)"
        } else {
            Write-Ok 'Theme hunk up to date - skipped'
        }
    } finally {
        Remove-Item $tmp -ErrorAction SilentlyContinue
    }
    $null = Set-OhMyPoshProfile -ProfilePath (Get-PwshProfilePath)
}

# Always runs under PowerShell 7 (its ConvertFrom-Json tolerates comments and
# returns ordered hashtables with -AsHashtable).
# Outputs 'ok', or 'missing' if the WSL profile for $Distro is not in the
# settings yet (Windows Terminal adds it on its next start).
$TerminalMerge = {
    param([string]$Path, [string]$Distro)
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
    # Start the WSL profile in the Linux home directory. Only existing entries
    # are changed: a profile without the GUID Windows Terminal generates would
    # show up as a second Ubuntu profile.
    $found = $false
    if ($profiles.Contains('list')) {
        foreach ($p in $profiles['list']) {
            if ($p['source'] -eq 'Microsoft.WSL' -and $p['name'] -eq $Distro) {
                $p['startingDirectory'] = '~'
                $found = $true
            }
        }
    }
    $json = $settings | ConvertTo-Json -Depth 32
    [IO.File]::WriteAllText($Path, $json, [Text.UTF8Encoding]::new($false))
    if ($found) { 'ok' } else { 'missing' }
}

function Get-TerminalSettingsPath {
    "$env:LOCALAPPDATA\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json"
}

function Set-TerminalDefaults {
    param([Parameter(Mandatory)][string]$Path)
    if ($PSVersionTable.PSVersion.Major -ge 7) {
        $result = & $TerminalMerge $Path $Distro
    } else {
        $result = pwsh -NoProfile -Command $TerminalMerge -args $Path, $Distro
        if ($LASTEXITCODE -ne 0) { throw "Could not apply Windows Terminal settings" }
    }
    Write-Ok "Windows Terminal configured ($Path, backup next to it)"
    if (@($result)[-1] -eq 'missing') {
        Write-Warn "No $Distro profile in Windows Terminal yet, so its start directory (~) was not set. Open Windows Terminal once, then run this script again."
    }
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
    Install-OhMyPoshConfig
    Set-TerminalDefaults -Path (Get-TerminalSettingsPath)
    $ubuntu = Install-Ubuntu
    if ($ubuntu -eq 'RebootRequired') { return }
    if ($ubuntu -eq 'Installed') { Restart-Wsl }
    Invoke-LinuxSetup
    Write-Ok 'Done. Restart Windows Terminal so the font and prompt take effect.'
}

if ($env:WSL_SETUP_NO_MAIN -ne '1') { Invoke-Main }
