# Tests for windows/setup.ps1. Usage: pwsh -NoProfile -ExecutionPolicy Bypass -File Test-Setup.ps1
$ErrorActionPreference = 'Stop'
$env:WSL_SETUP_NO_MAIN = '1'
$SetupPath = Join-Path $PSScriptRoot '..\..\windows\setup.ps1'
. $SetupPath

$script:Failures = 0
function Assert($Condition, $Message) {
    if (-not $Condition) { Write-Host "FAIL: $Message" -ForegroundColor Red; $script:Failures++ }
}
function New-TempDir { $d = Join-Path $env:TEMP ("wsl-setup-test-" + [guid]::NewGuid()); New-Item -ItemType Directory $d | Out-Null; $d }

# settings missing
$dir = New-TempDir
$path = Join-Path $dir 'LocalState\settings.json'
Set-TerminalDefaults -Path $path
Assert (Test-Path $path) 'settings missing: file not created'
if (Test-Path $path) {
    $s = Get-Content -Raw $path | ConvertFrom-Json
    Assert ($s.profiles.defaults.font.face -eq 'MesloLGL Nerd Font') 'settings missing: font.face'
    Assert ($s.profiles.defaults.font.weight -eq 'semi-bold') 'settings missing: font.weight'
    Assert ($s.profiles.defaults.colorScheme -eq 'Dimidium') 'settings missing: colorScheme'
    Assert ($s.profiles.defaults.cursorShape -eq 'vintage') 'settings missing: cursorShape'
    Assert ($s.profiles.defaults.opacity -eq 22) 'settings missing: opacity'
    Assert ($s.profiles.defaults.useAcrylic -eq $true) 'settings missing: useAcrylic'
}

# settings preserved
$dir = New-TempDir
$path = Join-Path $dir 'settings.json'
@'
{
    // comment
    "defaultProfile": "{574e775e-4f2a-5b96-ac1e-a2962a402336}",
    "profiles": {
        "defaults": { "historySize": 9000 },
        "list": [
            { "guid": "{574e775e-4f2a-5b96-ac1e-a2962a402336}", "name": "PowerShell" },
            { "guid": "{37e82b7f-3205-5f3c-a1b1-8031345374c3}", "name": "Ubuntu" }
        ]
    }
}
'@ | Set-Content -Path $path -Encoding utf8
Set-TerminalDefaults -Path $path
$s = Get-Content -Raw $path | ConvertFrom-Json
Assert ($s.defaultProfile -eq '{574e775e-4f2a-5b96-ac1e-a2962a402336}') 'settings preserved: defaultProfile'
Assert ($s.profiles.list.Count -eq 2) 'settings preserved: profiles'
Assert ($s.profiles.defaults.historySize -eq 9000) 'settings preserved: historySize'
Assert ($s.profiles.defaults.font.face -eq 'MesloLGL Nerd Font') 'settings preserved: font.face'
Assert (@(Get-ChildItem $dir -Filter 'settings.json.bak-*').Count -ge 1) 'settings preserved: no backup'

# idempotent
$first = Get-Content -Raw $path
Set-TerminalDefaults -Path $path
Assert ((Get-Content -Raw $path) -eq $first) 'idempotent: content changed'

# package via command
Assert (Test-PackageInstalled -Id 'Does.Not.Exist.WslSetup' -Command 'pwsh') 'package via command: pwsh not detected'
Assert (-not (Test-PackageInstalled -Id 'Does.Not.Exist.WslSetup' -Command 'nope-xyz-wslsetup')) 'package via command: false positive'

# ascii only
$bytes = [IO.File]::ReadAllBytes((Resolve-Path $SetupPath).ProviderPath)
Assert (-not ($bytes | Where-Object { $_ -gt 127 })) 'ascii only: setup.ps1 contains non-ASCII characters'

# parses in 5.1
$code = "[scriptblock]::Create([IO.File]::ReadAllText('$((Resolve-Path $SetupPath).ProviderPath)')) | Out-Null"
powershell.exe -NoProfile -Command $code
Assert ($LASTEXITCODE -eq 0) 'parses in 5.1: parse error'

# merge from 5.1 (hand-off to pwsh)
$dir = New-TempDir
$path = Join-Path $dir 'settings.json'
$setup = (Resolve-Path $SetupPath).ProviderPath
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "`$env:WSL_SETUP_NO_MAIN='1'; . '$setup'; Set-TerminalDefaults -Path '$path'" | Out-Null
Assert ($LASTEXITCODE -eq 0) 'merge from 5.1: exit code'
Assert ((Test-Path $path) -and ((Get-Content -Raw $path | ConvertFrom-Json).profiles.defaults.opacity -eq 22)) 'merge from 5.1: values missing'

# native stderr under 5.1 (Invoke-Quiet)
$setup = (Resolve-Path $SetupPath).ProviderPath
$probe = "`$ErrorActionPreference='Stop'; `$env:WSL_SETUP_NO_MAIN='1'; . '$setup'; " +
         "`$o = Invoke-Quiet cmd @('/c','echo out& echo err 1>&2& exit 3'); " +
         "if (`$LASTEXITCODE -eq 3 -and (`$o -join '').Trim() -eq 'out') { 'PASS' } else { 'BAD ' + `$LASTEXITCODE + ' ' + `$o }"
$r = powershell.exe -NoProfile -ExecutionPolicy Bypass -Command $probe 2>&1
Assert (($r -join ' ') -match 'PASS') "native stderr under 5.1: $r"

# wsl install failure is reported, not mistaken for reboot
function wsl.exe { $global:LASTEXITCODE = 1 }
$threw = $false
try { Install-Ubuntu | Out-Null } catch { $threw = $_.Exception.Message -match 'failed' }
Assert $threw 'wsl install failure: no error reported'

# wsl install success without distro -> reboot needed
function wsl.exe { $global:LASTEXITCODE = 0 }
Assert ((Install-Ubuntu) -eq 'RebootRequired') 'wsl install reboot: not detected as reboot'

# distro already present
function wsl.exe { $global:LASTEXITCODE = 0; if ($args -contains '-l') { 'Ubuntu' } }
Assert ((Install-Ubuntu) -eq 'Present') 'wsl present: not detected'

# fresh install succeeds -> Installed
$script:FakeInstalled = $false
function wsl.exe {
    $global:LASTEXITCODE = 0
    if ($args -contains '--install') { $script:FakeInstalled = $true }
    if ($args -contains '-l' -and $script:FakeInstalled) { 'Ubuntu' }
}
Assert ((Install-Ubuntu) -eq 'Installed') 'wsl fresh install: not detected'

# Restart-Wsl shuts WSL down
$script:WslCalls = @()
function wsl.exe { $script:WslCalls += ($args -join ' '); $global:LASTEXITCODE = 0 }
Restart-Wsl
Assert ($script:WslCalls -contains '--shutdown') "restart wsl: no --shutdown call ($($script:WslCalls -join '; '))"
Remove-Item function:wsl.exe

if ($script:Failures -gt 0) { Write-Host "Test-Setup: $($script:Failures) failure(s)" -ForegroundColor Red; exit 1 }
Write-Host 'Test-Setup: OK'
