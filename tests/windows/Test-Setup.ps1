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
'{ "profiles": { "list": [ { "name": "Ubuntu", "source": "Microsoft.WSL" } ] } }' | Set-Content -Path $path -Encoding utf8
$setup = (Resolve-Path $SetupPath).ProviderPath
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "`$env:WSL_SETUP_NO_MAIN='1'; . '$setup'; Set-TerminalDefaults -Path '$path'" | Out-Null
Assert ($LASTEXITCODE -eq 0) 'merge from 5.1: exit code'
Assert ((Test-Path $path) -and ((Get-Content -Raw $path | ConvertFrom-Json).profiles.defaults.opacity -eq 22)) 'merge from 5.1: values missing'
Assert (((Get-Content -Raw $path | ConvertFrom-Json).profiles.list[0].startingDirectory) -eq '~') 'merge from 5.1: Ubuntu start dir not set'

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

# Copy-FileIfChanged
$dir = New-TempDir
$src = Join-Path $dir 'src.json'; Set-Content -Path $src -Value '{"a":1}' -NoNewline
$dst = Join-Path $dir 'sub\dst.json'
Assert ((Copy-FileIfChanged -Source $src -Destination $dst) -eq $true) 'copy if changed: first copy not reported'
Assert ((Get-Content -Raw $dst) -eq '{"a":1}') 'copy if changed: content wrong'
Assert ((Copy-FileIfChanged -Source $src -Destination $dst) -eq $false) 'copy if changed: identical file rewritten'

# Set-ProfileBlock: create, replace, keep other lines, idempotent
$dir = New-TempDir
$prof = Join-Path $dir 'PowerShell\Microsoft.PowerShell_profile.ps1'
Set-ProfileBlock -Path $prof -Name 'demo' -Content 'Write-Host one'
Assert ((Get-Content -Raw $prof) -match '# >>> wsl-setup:demo >>>\r?\nWrite-Host one\r?\n# <<< wsl-setup:demo <<<') 'profile block: not created'
Add-Content -Path $prof -Value 'Write-Host mine'
Set-ProfileBlock -Path $prof -Name 'demo' -Content 'Write-Host two'
$c = Get-Content -Raw $prof
Assert (([regex]::Matches($c, 'wsl-setup:demo >>>')).Count -eq 1) 'profile block: duplicated'
Assert ($c -match 'Write-Host two' -and $c -notmatch 'Write-Host one') 'profile block: not replaced'
Assert ($c -match 'Write-Host mine') 'profile block: user line lost'
Set-ProfileBlock -Path $prof -Name 'demo' -Content 'Write-Host two'
Assert ((Get-Content -Raw $prof) -eq $c) 'profile block: not idempotent'

# Set-ProfileBlock: missing end marker -> error, file untouched
$dir = New-TempDir
$prof = Join-Path $dir 'p.ps1'
Set-Content -Path $prof -Value "# >>> wsl-setup:demo >>>`nold`nWrite-Host mine"
$before = Get-Content -Raw $prof
$threw = $false
try { Set-ProfileBlock -Path $prof -Name 'demo' -Content 'new' } catch { $threw = $true }
Assert $threw 'profile block: no error for missing end marker'
Assert ((Get-Content -Raw $prof) -eq $before) 'profile block: file changed despite missing end marker'

# Set-OhMyPoshProfile: writes managed block / skips unmanaged init
$dir = New-TempDir
$prof = Join-Path $dir 'p.ps1'
Assert ((Set-OhMyPoshProfile -ProfilePath $prof) -eq 'Written') 'omp profile: not written'
Assert ((Get-Content -Raw $prof) -match 'oh-my-posh init pwsh --config') 'omp profile: init line missing'
$prof2 = Join-Path $dir 'p2.ps1'
Set-Content -Path $prof2 -Value 'oh-my-posh init pwsh --config "D:\x.omp.json" | Invoke-Expression'
$before = Get-Content -Raw $prof2
Assert ((Set-OhMyPoshProfile -ProfilePath $prof2) -eq 'SkippedUnmanaged') 'omp profile: unmanaged init not detected'
Assert ((Get-Content -Raw $prof2) -eq $before) 'omp profile: unmanaged profile changed'

# profile block from 5.1
$dir = New-TempDir
$prof = Join-Path $dir 'p51.ps1'
Set-Content -Path $prof -Value 'Write-Host mine'
$setup = (Resolve-Path $SetupPath).ProviderPath
$r = powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "`$env:WSL_SETUP_NO_MAIN='1'; . '$setup'; Set-OhMyPoshProfile -ProfilePath '$prof'; Set-OhMyPoshProfile -ProfilePath '$prof'" 2>&1
$c = Get-Content -Raw $prof
Assert ($LASTEXITCODE -eq 0) "profile block from 5.1: exit code ($r)"
Assert (([regex]::Matches($c, 'wsl-setup:ohmyposh >>>')).Count -eq 1 -and $c -match 'Write-Host mine' -and $c -match 'oh-my-posh init pwsh') "profile block from 5.1: wrong content: $c"

# Ubuntu profile gets startingDirectory ~, other profiles untouched
$dir = New-TempDir
$path = Join-Path $dir 'settings.json'
@'
{
    "profiles": {
        "list": [
            { "guid": "{574e775e-4f2a-5b96-ac1e-a2962a402336}", "name": "PowerShell", "source": "Windows.Terminal.PowershellCore" },
            { "guid": "{37e82b7f-3205-5f3c-a1b1-8031345374c3}", "name": "Ubuntu", "source": "Microsoft.WSL" }
        ]
    }
}
'@ | Set-Content -Path $path -Encoding utf8
Set-TerminalDefaults -Path $path 6>&1 | Out-Null
$s = Get-Content -Raw $path | ConvertFrom-Json
$ubuntu = $s.profiles.list | Where-Object { $_.name -eq 'Ubuntu' }
$pwshProfile = $s.profiles.list | Where-Object { $_.name -eq 'PowerShell' }
Assert ($ubuntu.startingDirectory -eq '~') 'ubuntu start dir: not set to ~'
Assert ($null -eq $pwshProfile.startingDirectory) 'ubuntu start dir: other profile changed'
Assert ($s.profiles.list.Count -eq 2) 'ubuntu start dir: profile count changed'

# no Ubuntu profile yet -> nothing added, hint shown
$dir = New-TempDir
$path = Join-Path $dir 'settings.json'
'{ "profiles": { "list": [ { "name": "PowerShell", "source": "Windows.Terminal.PowershellCore" } ] } }' | Set-Content -Path $path -Encoding utf8
$out = Set-TerminalDefaults -Path $path 6>&1 | Out-String
$s = Get-Content -Raw $path | ConvertFrom-Json
Assert (@($s.profiles.list).Count -eq 1) 'ubuntu missing: profile added'
Assert ($out -match 'Ubuntu profile') "ubuntu missing: no hint ($out)"

if ($script:Failures -gt 0) { Write-Host "Test-Setup: $($script:Failures) failure(s)" -ForegroundColor Red; exit 1 }
Write-Host 'Test-Setup: OK'
