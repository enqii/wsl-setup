# WSL-Setup, Windows-Teil.
# Start in einer Admin-PowerShell:
#   irm https://raw.githubusercontent.com/enqii/wsl-setup/main/windows/setup.ps1 | iex
#
# Hinweis: Diese Datei bleibt reines ASCII (Windows PowerShell 5.1 liest
# UTF-8 ohne BOM als ANSI). Laeuft unter Windows PowerShell 5.1 und PowerShell 7.

$ErrorActionPreference = 'Stop'

$RepoUrl = 'https://github.com/enqii/wsl-setup'
$Distro = 'Ubuntu'

# Weitere Programme einfach hier ergaenzen. Command = Befehl, an dem eine
# Installation ausserhalb von winget (z. B. Microsoft Store) erkannt wird.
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

# Ruft ein natives Programm auf, ohne dass stderr-Ausgaben unter
# Windows PowerShell 5.1 (ErrorActionPreference=Stop) zum Abbruch fuehren.
# $LASTEXITCODE bleibt erhalten.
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
            Write-Ok "$($p.Id) bereits installiert - uebersprungen"
            continue
        }
        Write-Step "Installiere $($p.Id)"
        winget install --id $p.Id -e --accept-package-agreements --accept-source-agreements
        if ($LASTEXITCODE -ne 0) { throw "winget install $($p.Id) fehlgeschlagen (Exit $LASTEXITCODE)" }
    }
    Update-SessionPath
}

function Install-NerdFont {
    $file = 'MesloLGLNerdFont-Regular.ttf'
    $dirs = @("$env:WINDIR\Fonts", "$env:LOCALAPPDATA\Microsoft\Windows\Fonts")
    foreach ($d in $dirs) {
        if (Test-Path (Join-Path $d $file)) { Write-Ok 'Meslo Nerd Font bereits installiert - uebersprungen'; return }
    }
    Write-Step 'Installiere Meslo Nerd Font'
    oh-my-posh font install meslo
    if ($LASTEXITCODE -ne 0) { throw "oh-my-posh font install fehlgeschlagen (Exit $LASTEXITCODE)" }
}

# Laeuft immer unter PowerShell 7 (ConvertFrom-Json vertraegt dort Kommentare
# und liefert mit -AsHashtable geordnete Hashtables).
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
        if ($LASTEXITCODE -ne 0) { throw "Windows-Terminal-Einstellungen konnten nicht gesetzt werden" }
    }
    Write-Ok "Windows Terminal eingerichtet ($Path, Backup daneben)"
}

function Get-WslDistros {
    $out = Invoke-Quiet wsl.exe @('-l', '-q')
    if ($LASTEXITCODE -ne 0) { return @() }
    # wsl.exe gibt UTF-16 aus; Nullbytes entfernen
    @($out | ForEach-Object { ($_ -replace "`0", '').Trim() } | Where-Object { $_ })
}

function Install-Ubuntu {
    if ((Get-WslDistros) -contains $Distro) {
        Write-Ok "WSL-Distro $Distro bereits vorhanden - uebersprungen"
        return $true
    }
    Write-Step "Installiere WSL + $Distro"
    Write-Host '    Ubuntu fragt gleich nach Linux-Benutzername und Passwort.'
    Write-Host '    Landest du danach in einer Ubuntu-Shell: "exit" eingeben, dann geht es hier weiter.' -ForegroundColor Yellow
    wsl.exe --install -d $Distro
    # 3010 = Erfolg, Neustart erforderlich
    if ($LASTEXITCODE -ne 0 -and $LASTEXITCODE -ne 3010) {
        throw "wsl --install fehlgeschlagen (Exit $LASTEXITCODE). Ausgabe oben pruefen (z. B. Virtualisierung im BIOS)."
    }
    if ((Get-WslDistros) -notcontains $Distro) {
        Write-Warn 'WSL braucht vermutlich einen Neustart. Bitte neu starten und dieses Skript erneut ausfuehren.'
        return $false
    }
    return $true
}

function Invoke-LinuxSetup {
    Write-Step "Starte Linux-Setup in $Distro"
    $cmd = "if [ -d ~/repos/wsl-setup ]; then git -C ~/repos/wsl-setup pull --ff-only; " +
           "else git clone $RepoUrl ~/repos/wsl-setup; fi && ~/repos/wsl-setup/setup.sh"
    wsl.exe -d $Distro -- bash -lc $cmd
    if ($LASTEXITCODE -ne 0) { throw "Linux-Setup fehlgeschlagen (Exit $LASTEXITCODE)" }
}

function Test-Admin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    ([Security.Principal.WindowsPrincipal]$id).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Invoke-Main {
    if (-not (Test-Admin)) {
        Write-Warn 'Bitte in einer PowerShell "Als Administrator ausfuehren" starten.'
        return
    }
    Install-Packages
    Install-NerdFont
    Set-TerminalDefaults -Path (Get-TerminalSettingsPath)
    if (-not (Install-Ubuntu)) { return }
    Invoke-LinuxSetup
    Write-Ok 'Fertig. Windows Terminal neu starten, damit Schrift und Prompt greifen.'
}

if ($env:WSL_SETUP_NO_MAIN -ne '1') { Invoke-Main }
