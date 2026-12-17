#requires -Version 5.1
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\bin\install-windows.ps1')
. (Join-Path $PSScriptRoot '..\bin\upgrade-windows.ps1')
. (Join-Path $PSScriptRoot '..\bin\apply-dynafiler-settings.ps1')

$script:Passed = 0
$script:OriginalFunctions = @{}
$script:Calls = New-Object 'System.Collections.Generic.List[string]'

function Assert-True {
    param($Condition, [string]$Message)
    if (-not $Condition) { throw $Message }
}

function Assert-Throws {
    param([scriptblock]$Body, [string]$Pattern)
    $caught = $null
    try { & $Body | Out-Null } catch { $caught = $_.Exception.Message }
    Assert-True ($null -ne $caught -and $caught -like $Pattern) ("Expected error matching: {0}; got: {1}" -f $Pattern, $caught)
}

function Set-Mock {
    param([string]$Name, [scriptblock]$Body)
    if (-not $script:OriginalFunctions.ContainsKey($Name)) {
        $command = Get-Item -LiteralPath ("Function:{0}" -f $Name) -ErrorAction SilentlyContinue
        $script:OriginalFunctions[$Name] = $(if ($command) { $command.ScriptBlock } else { $null })
    }
    Set-Item -Path ("Function:script:{0}" -f $Name) -Value $Body
}

function Test-Case {
    param([string]$Name, [scriptblock]$Body)
    $script:Calls.Clear()
    try {
        & $Body
        $script:Passed++
        Write-Host ("PASS {0}" -f $Name)
    } finally {
        foreach ($functionName in @($script:OriginalFunctions.Keys)) {
            $original = $script:OriginalFunctions[$functionName]
            if ($null -eq $original) {
                Remove-Item -Path ("Function:{0}" -f $functionName)
            } else {
                Set-Item -Path ("Function:script:{0}" -f $functionName) -Value $original
            }
        }
        $script:OriginalFunctions.Clear()
    }
}

Test-Case 'Exact desktop and GitHub CLI package IDs, without Codex CLI' {
    $apps = @(Get-ManagedWindowsApps)
    Assert-True ($apps.Count -eq 4) 'Expected four managed apps.'
    Assert-True ($apps[0].Id -eq '9PLM9XGG6VKS' -and $apps[0].Source -eq 'msstore') 'Expected official desktop Store package.'
    Assert-True ($apps[3].Id -eq 'GitHub.cli' -and $apps[3].Source -eq 'winget') 'Expected GitHub CLI package.'
    Assert-True ($apps[1].Id -eq 'Google.Chrome' -and $apps[2].Id -eq 'Microsoft.VisualStudioCode') 'Unexpected package IDs.'
}

Test-Case 'Signed WinGet HRESULT is normalized' {
    Set-Mock 'winget.exe' { $global:LASTEXITCODE = -1978335212 }
    $code = Invoke-WingetNative -CommandArguments @('list')
    Assert-True ($code -eq 2316632084L) 'Signed HRESULT was not normalized.'
}

Test-Case 'Installed apps are not reinstalled' {
    Set-Mock 'Invoke-WingetNative' {
        param([string[]]$CommandArguments)
        $script:Calls.Add(($CommandArguments -join ' '))
        return 0
    }
    Install-WindowsApps
    Assert-True ($script:Calls.Count -eq 4) 'Only four list queries expected.'
    Assert-True (@($script:Calls | Where-Object { -not $_.StartsWith('list ') }).Count -eq 0) 'Unexpected install or upgrade.'
    Assert-True (($script:Calls -join ' ') -notlike '*Valve.Steam*') 'Steam must be explicitly selected even when installed.'
}

Test-Case 'Upgrade-only mode skips missing apps without installing them' {
    Set-Mock 'Invoke-WingetNative' {
        param([string[]]$CommandArguments)
        $script:Calls.Add(($CommandArguments -join ' '))
        if ($CommandArguments[0] -eq 'list' -and $CommandArguments[2] -ne 'GitHub.cli') {
            return 2316632084L
        }
        return 0
    }
    Install-WindowsApps -Upgrade -OnlyInstalled -IncludeSteam -IncludeDynaFiler
    $updates = @($script:Calls | Where-Object { $_.StartsWith('upgrade ') })
    Assert-True ($updates.Count -eq 1 -and $updates[0] -like '*GitHub.cli*') 'Only the installed app should upgrade.'
    Assert-True (@($script:Calls | Where-Object { $_.StartsWith('install ') }).Count -eq 0) 'No missing app should be installed.'
}

Test-Case 'Windows upgrade entry point does not run WSL or extension setup' {
    Set-Mock 'Assert-WindowsHost' {
        param([switch]$OnlyApps)
        Assert-True $OnlyApps 'Expected an app-only host check.'
    }
    Set-Mock 'Install-WindowsApps' {
        param([switch]$Upgrade, [switch]$OnlyInstalled, [switch]$IncludeSteam, [switch]$IncludeDynaFiler)
        Assert-True ($Upgrade -and $OnlyInstalled) 'Expected an installed-only upgrade.'
        Assert-True (-not ($IncludeSteam -or $IncludeDynaFiler)) 'Optional apps should require explicit selection.'
        $script:Calls.Add('installed-only-upgrade')
    }
    Set-Mock 'Install-WslExtension' { throw 'Unexpected extension setup.' }
    Set-Mock 'Initialize-Wsl' { throw 'Unexpected WSL setup.' }
    Invoke-WindowsUpgrade
    Assert-True ($script:Calls.Count -eq 1) 'Expected only the app upgrade.'
}

Test-Case 'Windows upgrade forwards explicit optional app selections' {
    Set-Mock 'Assert-WindowsHost' { param([switch]$OnlyApps) }
    Set-Mock 'Install-WindowsApps' {
        param([switch]$Upgrade, [switch]$OnlyInstalled, [switch]$IncludeSteam, [switch]$IncludeDynaFiler)
        Assert-True ($Upgrade -and $OnlyInstalled -and $IncludeSteam -and $IncludeDynaFiler) 'Expected an installed-only upgrade of the selected apps.'
    }
    Invoke-WindowsUpgrade -IncludeSteam -IncludeDynaFiler
}

Test-Case 'Opt-in Steam installs once and is kept on rerun' {
    $script:SteamInstalled = $false
    Set-Mock 'Invoke-WingetNative' {
        param([string[]]$CommandArguments)
        $script:Calls.Add(($CommandArguments -join ' '))
        if ($CommandArguments[2] -ne 'Valve.Steam') { return 0 }
        if ($CommandArguments[0] -eq 'list') {
            if ($script:SteamInstalled) { return 0 }
            return 2316632084L
        }
        $script:SteamInstalled = $true
        return 0
    }
    Install-WindowsApps -IncludeSteam
    Install-WindowsApps -IncludeSteam
    Assert-True $script:SteamInstalled 'Steam was not installed.'
    Assert-True ($script:Calls.Count -eq 11) 'Expected five queries per run and one installation.'
    $installs = @($script:Calls | Where-Object { $_.StartsWith('install ') })
    Assert-True ($installs.Count -eq 1 -and $installs[0] -like 'install --id Valve.Steam --exact --source winget *--silent --no-upgrade') 'Only the exact Steam package should be installed once.'
}

Test-Case 'Steam upgrades require both explicit options' {
    Set-Mock 'Invoke-WingetNative' {
        param([string[]]$CommandArguments)
        $script:Calls.Add(($CommandArguments -join ' '))
        if ($CommandArguments[0] -eq 'upgrade') { return 2316632107L }
        return 0
    }
    Install-WindowsApps -Upgrade
    Assert-True (($script:Calls -join ' ') -notlike '*Valve.Steam*') 'Default upgrades must not manage Steam.'
    Install-WindowsApps -IncludeSteam
    Assert-True (@($script:Calls | Where-Object { $_.StartsWith('upgrade --id Valve.Steam ') }).Count -eq 0) 'Selecting installed Steam must not upgrade it.'
    Install-WindowsApps -Upgrade -IncludeSteam
    Assert-True (@($script:Calls | Where-Object { $_.StartsWith('upgrade --id Valve.Steam --exact --source winget ') }).Count -eq 1) 'Expected one explicitly requested Steam upgrade.'
}

Test-Case 'Opt-in DynaFiler installs the Store package once without Steam' {
    $script:DynaFilerInstalled = $false
    Set-Mock 'Invoke-WingetNative' {
        param([string[]]$CommandArguments)
        $script:Calls.Add(($CommandArguments -join ' '))
        if ($CommandArguments[2] -ne '9P6MWCBSQFKK') { return 0 }
        if ($CommandArguments[0] -eq 'list') {
            if ($script:DynaFilerInstalled) { return 0 }
            return 2316632084L
        }
        $script:DynaFilerInstalled = $true
        return 0
    }
    Install-WindowsApps -IncludeDynaFiler
    Install-WindowsApps -IncludeDynaFiler
    $queries = @($script:Calls | Where-Object { $_ -like 'list --id 9P6MWCBSQFKK --exact --source msstore *' })
    $installs = @($script:Calls | Where-Object { $_.StartsWith('install ') })
    Assert-True ($queries.Count -eq 2) 'Expected one exact Store query per run.'
    Assert-True ($installs.Count -eq 1 -and $installs[0] -like 'install --id 9P6MWCBSQFKK --exact --source msstore *--silent --no-upgrade') 'Only the exact Store package should be installed once.'
    Assert-True (($script:Calls -join ' ') -notlike '*Valve.Steam*') 'Selecting DynaFiler must not include Steam.'
}

Test-Case 'Missing apps install only the exact selected packages' {
    Set-Mock 'Invoke-WingetNative' {
        param([string[]]$CommandArguments)
        $script:Calls.Add(($CommandArguments -join ' '))
        if ($CommandArguments[0] -eq 'list') { return 2316632084L }
        return 0
    }
    Install-WindowsApps
    Assert-True ($script:Calls.Count -eq 8) 'Expected one query and install per app.'
    Assert-True ($script:Calls[1] -like 'install --id 9PLM9XGG6VKS --exact --source msstore *--no-upgrade') 'Wrong Store installation.'
    Assert-True ($script:Calls[3] -like 'install --id Google.Chrome --exact --source winget *') 'Wrong Chrome installation.'
    Assert-True ($script:Calls[7] -like 'install --id GitHub.cli --exact --source winget *--no-upgrade') 'Wrong GitHub CLI installation.'
    Assert-True (($script:Calls -join ' ') -notlike '*--all*') 'Must not install/upgrade all applications.'
}

Test-Case 'WinGet query errors do not cause an install' {
    Set-Mock 'Invoke-WingetNative' {
        param([string[]]$CommandArguments)
        $script:Calls.Add(($CommandArguments -join ' '))
        return 5
    }
    Assert-Throws { Install-WindowsApps } '*no install attempted*'
    Assert-True ($script:Calls.Count -eq 1) 'Query failure must stop immediately.'
}

Test-Case 'Explicit upgrades confirm installed packages after the no-update HRESULT' {
    Set-Mock 'Invoke-WingetNative' {
        param([string[]]$CommandArguments)
        $script:Calls.Add(($CommandArguments -join ' '))
        if ($CommandArguments[0] -eq 'upgrade') { return 2316632107L }
        return 0
    }
    Install-WindowsApps -Upgrade
    Assert-True (@($script:Calls | Where-Object { $_.StartsWith('upgrade --id ') }).Count -eq 4) 'Expected four targeted upgrades.'
    Assert-True (@($script:Calls | Where-Object { $_.StartsWith('list --id ') }).Count -eq 8) 'Expected exact installation checks before and after no-update results.'
}

Test-Case 'All known no-change results require a confirmed installation' {
    foreach ($result in @(2316632107L, 2316632143L, 2316632161L)) {
        $script:NoChangeResult = $result
        $script:Queries = @{}
        Set-Mock 'Invoke-WingetNative' {
            param([string[]]$CommandArguments)
            $id = $CommandArguments[2]
            $script:Calls.Add(($CommandArguments -join ' '))
            if ($CommandArguments[0] -eq 'list') {
                if (-not $script:Queries.ContainsKey($id)) {
                    $script:Queries[$id] = 1
                    return 2316632084L
                }
                return 0
            }
            return $script:NoChangeResult
        }
        Install-WindowsApps
    }
    Assert-True (@($script:Calls | Where-Object { $_.StartsWith('install --id ') }).Count -eq 12) 'Expected install attempts for initially missing packages.'
    Assert-True (@($script:Calls | Where-Object { $_.StartsWith('list --id ') }).Count -eq 24) 'Every no-change result must be verified.'
}

Test-Case 'A no-change result with missing or unreadable installation remains an error' {
    foreach ($queryResult in @(2316632084L, 5)) {
        $script:QueryResult = $queryResult
        foreach ($result in @(2316632107L, 2316632143L, 2316632161L)) {
            $script:NoChangeResult = $result
            $script:QueryCount = 0
            Set-Mock 'Invoke-WingetNative' {
                param([string[]]$CommandArguments)
                if ($CommandArguments[0] -eq 'list') {
                    $script:QueryCount++
                    if ($script:QueryCount -eq 1) { return 2316632084L }
                    return $script:QueryResult
                }
                return $script:NoChangeResult
            }
            Assert-Throws { Install-WindowsApps } '*installation could not be confirmed*'
        }
    }
}

Test-Case 'Unknown versions and download integrity failures are not hidden by installed packages' {
    foreach ($result in @(2316632144L, 2316632081L)) {
        $script:FailureResult = $result
        Set-Mock 'Invoke-WingetNative' {
            param([string[]]$CommandArguments)
            if ($CommandArguments[0] -eq 'list') { return 0 }
            return $script:FailureResult
        }
        Assert-Throws { Install-WindowsApps -Upgrade } '*upgrade failed*'
    }
}

Test-Case 'Installer failures stop later app installations' {
    Set-Mock 'Invoke-WingetNative' {
        param([string[]]$CommandArguments)
        $script:Calls.Add(($CommandArguments -join ' '))
        if ($CommandArguments[0] -eq 'list') { return 2316632084L }
        return 1603
    }
    Assert-Throws { Install-WindowsApps } '*install failed*'
    Assert-True ($script:Calls.Count -eq 2) 'Failed installation must stop the batch.'
}

Test-Case 'Retry after a partial failure installs only the remaining packages' {
    $script:Installed = @{}
    $script:FailOnce = $true
    Set-Mock 'Invoke-WingetNative' {
        param([string[]]$CommandArguments)
        $id = $CommandArguments[2]
        $script:Calls.Add(($CommandArguments -join ' '))
        if ($CommandArguments[0] -eq 'list') {
            if ($script:Installed.ContainsKey($id)) { return 0 }
            return 2316632084L
        }
        if ($id -eq 'Google.Chrome' -and $script:FailOnce) {
            $script:FailOnce = $false
            return 1603
        }
        $script:Installed[$id] = $true
        return 0
    }
    Assert-Throws { Install-WindowsApps } '*install failed for Google.Chrome*'
    Assert-True ($script:Installed.Count -eq 1) 'Only the first app should have been installed.'
    Install-WindowsApps
    Install-WindowsApps
    Assert-True ($script:Installed.Count -eq 4) 'All managed packages should be present after retry.'
    Assert-True (@($script:Calls | Where-Object { $_.StartsWith('install --id 9PLM9XGG6VKS ') }).Count -eq 1) 'The completed installation was repeated.'
    Assert-True (@($script:Calls | Where-Object { $_.StartsWith('install --id Microsoft.VisualStudioCode ') }).Count -eq 1) 'VS Code should install only after recovery.'
}

Test-Case 'Full setup resumes WSL preparation and can be repeated after completion' {
    $script:Installed = @{}
    $script:ExtensionInstalled = $false
    $script:WslInstalled = $false
    $script:LinuxUserReady = $false
    Set-Mock 'Assert-WindowsHost' { param([switch]$OnlyApps) }
    Set-Mock 'Invoke-WingetNative' {
        param([string[]]$CommandArguments)
        $id = $CommandArguments[2]
        $script:Calls.Add(($CommandArguments -join ' '))
        if ($CommandArguments[0] -eq 'list') {
            if ($script:Installed.ContainsKey($id)) { return 0 }
            return 2316632084L
        }
        if ($CommandArguments[0] -eq 'upgrade') { return 2316632107L }
        $script:Installed[$id] = $true
        return 0
    }
    Set-Mock 'Find-WindowsCode' { 'synthetic-code' }
    Set-Mock 'synthetic-code' {
        $global:LASTEXITCODE = 0
        if ($args[0] -eq '--list-extensions') {
            if ($script:ExtensionInstalled) { 'ms-vscode-remote.remote-wsl' }
        } else {
            $script:ExtensionInstalled = $true
            $script:Calls.Add('install-extension')
        }
    }
    Set-Mock 'Get-WslDistribution' {
        param([string]$Name)
        if ($script:WslInstalled) { [pscustomobject]@{ Name = $Name; Version = 2 } }
    }
    Set-Mock 'Install-WslDistribution' {
        param([string]$Name)
        $script:WslInstalled = $true
        $script:Calls.Add('install-wsl')
    }
    Set-Mock 'Invoke-WslCapture' {
        param([string[]]$CommandArguments)
        if ($script:LinuxUserReady) { return '1000' }
        return '0'
    }
    Set-Mock 'Install-WslDotfiles' { param([string]$Name) $script:Calls.Add('linux-setup') }
    Assert-True (-not (Invoke-WindowsSetup -Name Ubuntu)) 'The first run should wait for WSL preparation.'
    Assert-True (-not (Invoke-WindowsSetup -Name Ubuntu)) 'The next run should wait for a regular Linux user.'
    $script:LinuxUserReady = $true
    foreach ($iteration in 1..3) {
        Assert-True (Invoke-WindowsSetup -Name Ubuntu) 'A ready setup should support consecutive reruns.'
    }
    Assert-True (Invoke-WindowsSetup -Name Ubuntu -Upgrade) 'Up-to-date packages should not fail the full setup.'
    Assert-True (@($script:Calls | Where-Object { $_.StartsWith('install --id ') }).Count -eq 4) 'Managed packages should be installed once each.'
    Assert-True (@($script:Calls | Where-Object { $_ -eq 'install-extension' }).Count -eq 1) 'The extension was reinstalled.'
    Assert-True (@($script:Calls | Where-Object { $_ -eq 'install-wsl' }).Count -eq 1) 'The WSL distribution was reinstalled.'
    Assert-True (@($script:Calls | Where-Object { $_ -eq 'linux-setup' }).Count -eq 4) 'Each ready run should reapply Linux settings.'
}

Test-Case 'AppsOnly does not touch WSL' {
    Set-Mock 'Assert-WindowsHost' { param([switch]$OnlyApps) Assert-True $OnlyApps 'Apps-only host check expected.' }
    Set-Mock 'Install-WindowsApps' { param([switch]$Upgrade) $script:Calls.Add('apps') }
    Set-Mock 'Install-WslExtension' { $script:Calls.Add('extension') }
    Set-Mock 'Initialize-Wsl' { throw 'Unexpected WSL operation.' }
    Assert-True (Invoke-WindowsSetup -Name Ubuntu -OnlyApps) 'Apps-only setup should complete.'
    Assert-True (($script:Calls -join ',') -eq 'apps,extension') 'Wrong apps-only operations.'
}

Test-Case 'Setup forwards optional app selections in AppsOnly upgrade mode' {
    Set-Mock 'Assert-WindowsHost' { param([switch]$OnlyApps) Assert-True $OnlyApps 'Apps-only host check expected.' }
    Set-Mock 'Install-WindowsApps' {
        param([switch]$Upgrade, [switch]$IncludeSteam, [switch]$IncludeDynaFiler)
        Assert-True ($Upgrade -and $IncludeSteam -and $IncludeDynaFiler) 'Optional app selections and upgrade mode were not forwarded.'
        $script:Calls.Add('apps-with-options')
    }
    Set-Mock 'Install-WslExtension' { $script:Calls.Add('extension') }
    Set-Mock 'Initialize-Wsl' { throw 'Unexpected WSL operation.' }
    Assert-True (Invoke-WindowsSetup -Name Ubuntu -OnlyApps -Upgrade -IncludeSteam -IncludeDynaFiler) 'Opt-in apps-only setup should complete.'
    Assert-True (($script:Calls -join ',') -eq 'apps-with-options,extension') 'Wrong opt-in apps-only operations.'
}

Test-Case 'New WSL installation stops before Linux bootstrap' {
    Set-Mock 'Get-WslDistribution' { param([string]$Name) return $null }
    Set-Mock 'Install-WslDistribution' { param([string]$Name) $script:Calls.Add($Name) }
    Set-Mock 'Install-WslDotfiles' { throw 'Unexpected bootstrap before restart/user creation.' }
    Assert-True (-not (Initialize-Wsl -Name 'Ubuntu-24.04')) 'New WSL setup must report pending.'
    Assert-True (($script:Calls -join ',') -eq 'Ubuntu-24.04') 'Wrong installation target.'
}

Test-Case 'WSL1 is neither replaced nor converted automatically' {
    Set-Mock 'Get-WslDistribution' { param([string]$Name) [pscustomobject]@{ Name = $Name; Version = 1 } }
    Set-Mock 'Install-WslDistribution' { throw 'Unexpected reinstall.' }
    Set-Mock 'Install-WslDotfiles' { throw 'Unexpected bootstrap.' }
    Assert-Throws { Initialize-Wsl -Name Ubuntu } '*WSL1*'
}

Test-Case 'Root is never used as the dotfiles account' {
    Set-Mock 'Get-WslDistribution' { param([string]$Name) [pscustomobject]@{ Name = $Name; Version = 2 } }
    Set-Mock 'Invoke-WslCapture' { param([string[]]$CommandArguments) '0' }
    Set-Mock 'Install-WslDotfiles' { throw 'Unexpected root bootstrap.' }
    Assert-True (-not (Initialize-Wsl -Name Ubuntu)) 'Root must report pending user setup.'
}

Test-Case 'Ready WSL2 hands off using its registered name' {
    Set-Mock 'Get-WslDistribution' { param([string]$Name) [pscustomobject]@{ Name = 'Ubuntu-24.04'; Version = 2 } }
    Set-Mock 'Invoke-WslCapture' { param([string[]]$CommandArguments) '1000' }
    Set-Mock 'Install-WslDotfiles' { param([string]$Name) $script:Calls.Add($Name) }
    Assert-True (Initialize-Wsl -Name 'ubuntu-24.04') 'Expected successful bootstrap.'
    Assert-True (($script:Calls -join ',') -eq 'Ubuntu-24.04') 'Must use the registered distribution name.'
}

Test-Case 'An unavailable WSL environment is not reinstalled' {
    Set-Mock 'Get-WslDistribution' { param([string]$Name) [pscustomobject]@{ Name = $Name; Version = 2 } }
    Set-Mock 'Invoke-WslCapture' { param([string[]]$CommandArguments) throw 'WSL command failed.' }
    Set-Mock 'Install-WslDistribution' { throw 'Unexpected reinstall.' }
    Assert-Throws { Initialize-Wsl -Name Ubuntu } '*WSL command failed*'
}

Test-Case 'Bootstrap uses a UTF8 LF file and retains interactive stdin' {
    $script:TemporaryBootstrap = $null
    Set-Mock 'Invoke-WslCapture' {
        param([string[]]$CommandArguments)
        $script:TemporaryBootstrap = $CommandArguments[-1]
        Assert-True (Test-Path -LiteralPath $script:TemporaryBootstrap) 'Temporary bootstrap is missing.'
        $bytes = [IO.File]::ReadAllBytes($script:TemporaryBootstrap)
        Assert-True (-not ($bytes[0] -eq 239 -and $bytes[1] -eq 187)) 'Unexpected UTF8 BOM.'
        Assert-True (-not ($bytes -contains 13)) 'Unexpected CRLF line endings.'
        '/mnt/c/temporary path/bootstrap.sh'
    }
    Set-Mock 'Invoke-WslBootstrapNative' {
        param([string]$Name, [string]$LinuxPath)
        Assert-True ($Name -eq 'Ubuntu' -and $LinuxPath -eq '/mnt/c/temporary path/bootstrap.sh') 'Path with spaces was not preserved.'
        $script:Calls.Add('bootstrap')
    }
    Install-WslDotfiles -Name Ubuntu
    Assert-True (($script:Calls -join ',') -eq 'bootstrap') 'Expected one bootstrap.'
    Assert-True (-not (Test-Path -LiteralPath $script:TemporaryBootstrap)) 'Temporary bootstrap was not removed.'
}

Test-Case 'Temporary files are removed after Linux setup failure' {
    $script:TemporaryBootstrap = $null
    Set-Mock 'Invoke-WslCapture' {
        param([string[]]$CommandArguments)
        $script:TemporaryBootstrap = $CommandArguments[-1]
        '/mnt/c/bootstrap.sh'
    }
    Set-Mock 'Invoke-WslBootstrapNative' { param([string]$Name, [string]$LinuxPath) throw 'Synthetic setup failure.' }
    Assert-Throws { Install-WslDotfiles -Name Ubuntu } '*Synthetic setup failure*'
    Assert-True (-not (Test-Path -LiteralPath $script:TemporaryBootstrap)) 'Failed bootstrap left a temporary file.'
}

Test-Case 'Console child output is visible without being captured as the process result' {
    $result = @(Invoke-ConsoleNative -FilePath $env:ComSpec -CommandArguments @('/d', '/c', 'echo synthetic-linux-console-output'))
    Assert-True ($result.Count -eq 1 -and $result[0] -eq 0) 'Child output must not enter the success stream or replace the exit code.'
    $result = @(Invoke-ConsoleNative -FilePath $env:ComSpec -CommandArguments @('/d', '/c', 'exit /b 37'))
    Assert-True ($result.Count -eq 1 -and $result[0] -eq 37) 'A failed console child must preserve its exit code.'
}

Test-Case 'WSL console launch keeps a boolean setup result and quotes Unicode paths with spaces' {
    $script:LinuxConsolePath = '/mnt/c/' + [char]0x65e5 + [char]0x672c + ' User/bootstrap.sh'
    Set-Mock 'Get-WslDistribution' { param([string]$Name) [pscustomobject]@{ Name = $Name; Version = 2 } }
    Set-Mock 'Invoke-WslCapture' { param([string[]]$CommandArguments) '1000' }
    Set-Mock 'Install-WslDotfiles' {
        param([string]$Name)
        Invoke-WslBootstrapNative -Name $Name -LinuxPath $script:LinuxConsolePath
    }
    Set-Mock 'Get-Command' {
        param([string]$Name, $ErrorAction)
        [pscustomobject]@{ Source = 'C:\Windows\System32\wsl.exe' }
    }
    Set-Mock 'Invoke-ConsoleNative' {
        param([string]$FilePath, [string[]]$CommandArguments)
        Assert-True ($FilePath -eq 'C:\Windows\System32\wsl.exe') 'Unexpected WSL executable.'
        Assert-True (($CommandArguments[0..5] -join ' ') -eq '--distribution Ubuntu --exec bash --noprofile --norc') 'Unexpected WSL command.'
        Assert-True ($CommandArguments.Count -eq 7 -and $CommandArguments[6] -eq ('"' + $script:LinuxConsolePath + '"')) 'The Unicode script path must remain one quoted argument.'
        $script:Calls.Add('console-linux-setup')
        return 0
    }
    # This output used to become part of $ready and disappear from the screen.
    Set-Mock 'wsl.exe' { $global:LASTEXITCODE = 0; 'synthetic captured Linux output' }
    $ready = Initialize-Wsl -Name Ubuntu
    Assert-True ($ready -is [bool] -and $ready) 'Linux output must not be captured into the readiness result.'
    Assert-True (($script:Calls -join ',') -eq 'console-linux-setup') 'Expected the console execution path.'
}

Test-Case 'A failed WSL console process stops the setup' {
    Set-Mock 'Get-Command' {
        param([string]$Name, $ErrorAction)
        [pscustomobject]@{ Source = 'C:\Windows\System32\wsl.exe' }
    }
    Set-Mock 'Invoke-ConsoleNative' { param([string]$FilePath, [string[]]$CommandArguments) 37 }
    Set-Mock 'wsl.exe' { $global:LASTEXITCODE = 0 }
    Assert-Throws { Invoke-WslBootstrapNative -Name Ubuntu -LinuxPath /mnt/c/bootstrap.sh } '*Linux setup failed (exit 37)*'
}

Test-Case 'WSL capture preserves Unicode and restores console encoding' {
    $previous = [Console]::OutputEncoding.CodePage
    Set-Mock 'wsl.exe' {
        Assert-True ([Console]::OutputEncoding.CodePage -eq 65001) 'WSL output must be decoded as UTF8.'
        $global:LASTEXITCODE = 0
        '/mnt/c/' + [char]0x65e5 + [char]0x672c + ' User/bootstrap.sh'
    }
    $translated = Invoke-WslCapture -CommandArguments @('synthetic')
    Assert-True ($translated -eq ('/mnt/c/' + [char]0x65e5 + [char]0x672c + ' User/bootstrap.sh')) 'Unicode path was not preserved.'
    Assert-True ([Console]::OutputEncoding.CodePage -eq $previous) 'Console encoding was not restored.'
}

Test-Case 'WSL capture restores console encoding on failure' {
    $previous = [Console]::OutputEncoding.CodePage
    Set-Mock 'wsl.exe' { $global:LASTEXITCODE = 37 }
    Assert-Throws { Invoke-WslCapture -CommandArguments @('synthetic') } '*WSL command failed (exit 37)*'
    Assert-True ([Console]::OutputEncoding.CodePage -eq $previous) 'Failed capture changed the console encoding.'
}

Test-Case 'WSL registrations are selected by exact name and version' {
    Set-Mock 'Test-Path' { param([string]$LiteralPath) return $true }
    Set-Mock 'Get-ChildItem' { param([string]$LiteralPath) [pscustomobject]@{ PSPath = 'synthetic:one' }; [pscustomobject]@{ PSPath = 'synthetic:two' } }
    Set-Mock 'Get-ItemProperty' {
        param([string]$LiteralPath)
        if ($LiteralPath -eq 'synthetic:one') { return [pscustomobject]@{ DistributionName = 'Ubuntu-Other'; Version = 1 } }
        [pscustomobject]@{ DistributionName = 'Ubuntu'; Version = 2 }
    }
    $selected = Get-WslDistribution -Name Ubuntu
    Assert-True ($selected.Name -eq 'Ubuntu' -and $selected.Version -eq 2) 'Wrong WSL registration.'
}

Test-Case 'WSL elevation uses only the selected installation command' {
    Set-Mock 'Get-Command' { param([string]$Name, $ErrorAction) [pscustomobject]@{ Source = 'C:\Windows\System32\wsl.exe' } }
    Set-Mock 'Start-Process' {
        param([string]$FilePath, [string[]]$ArgumentList, [string]$Verb, [switch]$Wait, [switch]$PassThru)
        Assert-True ($FilePath -eq 'C:\Windows\System32\wsl.exe' -and $Verb -eq 'RunAs' -and $Wait -and $PassThru) 'Wrong elevation call.'
        Assert-True (($ArgumentList -join ' ') -eq '--install --distribution Ubuntu-24.04 --no-launch') 'Wrong WSL arguments.'
        [pscustomobject]@{ ExitCode = 3010 }
    }
    Install-WslDistribution -Name 'Ubuntu-24.04'
}

Test-Case 'VS Code extension is installed once' {
    Set-Mock 'Find-WindowsCode' { 'synthetic-code' }
    Set-Mock 'synthetic-code' {
        $global:LASTEXITCODE = 0
        $script:Calls.Add(($args -join ' '))
        if ($args[0] -eq '--list-extensions') { 'other.extension' }
    }
    Install-WslExtension
    Assert-True (($script:Calls -join ',') -eq '--list-extensions,--install-extension ms-vscode-remote.remote-wsl') 'Unexpected extension operations.'
}

Test-Case 'Existing VS Code WSL extension is not reinstalled' {
    Set-Mock 'Find-WindowsCode' { 'synthetic-code' }
    Set-Mock 'synthetic-code' {
        $global:LASTEXITCODE = 0
        $script:Calls.Add(($args -join ' '))
        'ms-vscode-remote.remote-wsl'
    }
    Install-WslExtension
    Assert-True (($script:Calls -join ',') -eq '--list-extensions') 'Unexpected extension reinstall.'
}

Test-Case 'DynaFiler merges managed entries into the INI and backs it up once' {
    Set-Mock 'Assert-DynaFilerClosed' {}
    $iniPath = [IO.Path]::GetTempFileName()
    $backupPath = $null
    try {
        $folderName = [string][char]0x65E5
        $original = @(
            '[Option]'
            'LayeredAlpha=176'
            'QueryFlag=181'
            'FilerOpt=100'
            'StartSizeMode=1'
            '[KeyMap_Dir]'
            '37=6'
            '39=7'
            '[KeyMap_Graph]'
            '37=6'
            '39=7'
            '8=49'
            '32=48'
            '[DirHistory]'
            "Dir0=C:\$folderName"
            ''
        ) -join [Environment]::NewLine
        [IO.File]::WriteAllText($iniPath, $original, [Text.Encoding]::Unicode)
        $settings = Import-PowerShellDataFile -LiteralPath (Join-Path $PSScriptRoot '..\src\windows\dynafiler.psd1')
        $originalHash = (Get-FileHash -LiteralPath $iniPath).Hash
        $preview = Merge-DynaFilerSettings -IniPath $iniPath -Settings $settings -Preview
        Assert-True ($preview.ChangedCount -eq 9 -and -not $preview.BackupPath) 'Preview should report nine changes without a backup.'
        Assert-True ((Get-FileHash -LiteralPath $iniPath).Hash -eq $originalHash) 'Preview modified the INI.'

        $result = Merge-DynaFilerSettings -IniPath $iniPath -Settings $settings
        $backupPath = $result.BackupPath
        Assert-True ($result.ChangedCount -eq 9) 'The merge should apply all nine managed entries.'
        Assert-True ((Get-FileHash -LiteralPath $backupPath).Hash -eq $originalHash) 'Backup must match the original INI.'
        $actual = [IO.File]::ReadAllText($iniPath)
        Assert-True ($actual.Contains('StartSizeMode=1') -and $actual.Contains("Dir0=C:\$folderName")) 'The merge must keep unrelated options and Unicode history.'
        Assert-True ($actual.Contains('QueryFlag=149')) 'Only the extra deletion confirmation bit should be cleared.'
        Assert-True ($actual.Contains('FilerOpt=8388708')) 'The wrap bit should be enabled alongside the existing filer options.'
        Assert-True ($actual.Contains('LayeredAlpha=128') -and $actual.Contains('ProportionalFont=0')) 'Expected the managed display settings.'
        Assert-True ($actual.Contains('46=17') -and $actual.Contains('74=22') -and $actual.Contains('35=54')) 'Expected the managed key assignments.'
        $left = [Dotfiles.DynaFilerProfile]::Read($iniPath, 'KeyMap_Graph', '37')
        $right = [Dotfiles.DynaFilerProfile]::Read($iniPath, 'KeyMap_Graph', '39')
        Assert-True ($left -eq '49' -and $right -eq '48') 'The image viewer arrows should open the previous and next images.'
        $directoryLeft = [Dotfiles.DynaFilerProfile]::Read($iniPath, 'KeyMap_Dir', '37')
        $directoryRight = [Dotfiles.DynaFilerProfile]::Read($iniPath, 'KeyMap_Dir', '39')
        Assert-True ($directoryLeft -eq '6' -and $directoryRight -eq '7') 'The directory view should keep its left and right arrows.'
        $backspace = [Dotfiles.DynaFilerProfile]::Read($iniPath, 'KeyMap_Graph', '8')
        $space = [Dotfiles.DynaFilerProfile]::Read($iniPath, 'KeyMap_Graph', '32')
        Assert-True ($backspace -eq '49' -and $space -eq '48') 'The existing image navigation shortcuts should remain available.'

        $appliedHash = (Get-FileHash -LiteralPath $iniPath).Hash
        $rerun = Merge-DynaFilerSettings -IniPath $iniPath -Settings $settings
        Assert-True ($rerun.ChangedCount -eq 0 -and -not $rerun.BackupPath) 'A no-op rerun must not create a backup.'
        Assert-True ((Get-FileHash -LiteralPath $iniPath).Hash -eq $appliedHash) 'A no-op rerun must not rewrite the INI.'
    } finally {
        if ($backupPath) { Remove-Item -LiteralPath $backupPath }
        Remove-Item -LiteralPath $iniPath
    }
}

Test-Case 'DynaFiler stops before changing the INI when a masked entry is missing' {
    $iniPath = [IO.Path]::GetTempFileName()
    try {
        $original = "[Option]`r`nLayeredAlpha=176`r`n"
        [IO.File]::WriteAllText($iniPath, $original, [Text.Encoding]::Unicode)
        $settings = @{ Option = @{ LayeredAlpha = '128'; QueryFlag = @{ ClearBits = 0x20 } } }
        Assert-Throws { Merge-DynaFilerSettings -IniPath $iniPath -Settings $settings } '*QueryFlag must contain an integer*'
        Assert-True ([IO.File]::ReadAllText($iniPath) -ceq $original) 'An incomplete flag entry must leave the original INI intact.'
    } finally {
        Remove-Item -LiteralPath $iniPath
    }
}

. (Join-Path $PSScriptRoot 'test_windows_keyboard.ps1')
. (Join-Path $PSScriptRoot 'test_windows_printer.ps1')

Write-Host ("{0} Windows tests passed." -f $script:Passed)
