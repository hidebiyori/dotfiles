#requires -Version 5.1
[CmdletBinding()]
param([switch]$Preview)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

function Get-DynaFilerIniPath {
    $package = Get-AppxPackage -Name 'hx2.DynaFiler'
    if (-not $package) {
        throw 'Install the Microsoft Store version of DynaFiler first.'
    }
    Join-Path $env:LOCALAPPDATA ('Packages\{0}\LocalCache\Local\Dyna\Dyna.INI' -f $package.PackageFamilyName)
}

function Assert-DynaFilerClosed {
    if (Get-Process -Name 'Dyna' -ErrorAction SilentlyContinue) {
        throw 'Close DynaFiler before applying its settings.'
    }
}

function Merge-DynaFilerSettings {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$IniPath,
        [Parameter(Mandatory)][hashtable]$Settings,
        [switch]$Preview
    )

    if (-not (Test-Path -LiteralPath $IniPath -PathType Leaf)) {
        throw 'Open DynaFiler once and close it to create Dyna.INI.'
    }
    $iniFile = Get-Item -LiteralPath $IniPath

    if (-not ('Dotfiles.DynaFilerProfile' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;
using System.Text;

namespace Dotfiles {
    public static class DynaFilerProfile {
        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, ExactSpelling = true)]
        private static extern uint GetPrivateProfileStringW(string section, string key,
            string fallback, StringBuilder result, uint capacity, string path);

        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, ExactSpelling = true, SetLastError = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool WritePrivateProfileStringW(string section, string key, string value, string path);

        public static string Read(string path, string section, string key) {
            var buffer = new StringBuilder(32768);
            GetPrivateProfileStringW(section, key, null, buffer, (uint)buffer.Capacity, path);
            return buffer.ToString();
        }

        public static void Write(string path, string section, string key, string value) {
            if (!WritePrivateProfileStringW(section, key, value, path)) {
                throw new Win32Exception(Marshal.GetLastWin32Error());
            }
            if (!String.Equals(Read(path, section, key), value, StringComparison.Ordinal)) {
                throw new InvalidOperationException("Could not read back the updated INI entry.");
            }
        }
    }
}
'@
    }

    $originalHash = (Get-FileHash -LiteralPath $iniFile.FullName).Hash
    $changes = @(foreach ($section in $Settings.Keys) {
        foreach ($key in $Settings[$section].Keys) {
            $current = [Dotfiles.DynaFilerProfile]::Read($iniFile.FullName, $section, $key)
            $setting = $Settings[$section][$key]
            if ($setting -is [hashtable]) {
                $flags = 0L
                if (-not [long]::TryParse($current, [ref]$flags)) {
                    throw ("[{0}] {1} must contain an integer. Save DynaFiler's settings before applying these options." -f $section, $key)
                }
                $clearBits = [long]$setting['ClearBits']
                $setBits = [long]$setting['SetBits']
                $setting = ($flags -band (-bnot $clearBits)) -bor $setBits
            }
            $value = [string]$setting
            if ($current -cne $value) {
                [pscustomobject]@{ Section = $section; Key = $key; Value = $value }
            }
        }
    })
    if ($Preview -or -not $changes) {
        return [pscustomobject]@{ ChangedCount = $changes.Count; BackupPath = $null }
    }

    Assert-DynaFilerClosed
    $id = [guid]::NewGuid().ToString('N')
    $stagedPath = Join-Path $iniFile.DirectoryName ("dotfiles-dyna-$id.ini")
    $backupPath = '{0}.before-dotfiles-{1}-{2}.bak' -f $iniFile.FullName, (Get-Date -Format 'yyyyMMdd-HHmmss'), $id.Substring(0, 8)
    try {
        [IO.File]::Copy($iniFile.FullName, $stagedPath)
        foreach ($change in $changes) {
            [Dotfiles.DynaFilerProfile]::Write($stagedPath, $change.Section, $change.Key, $change.Value)
        }
        Assert-DynaFilerClosed
        if ((Get-FileHash -LiteralPath $iniFile.FullName).Hash -ne $originalHash) {
            throw 'Dyna.INI changed during the update. Rerun the command after closing DynaFiler.'
        }
        [IO.File]::Replace($stagedPath, $iniFile.FullName, $backupPath)
    } finally {
        if (Test-Path -LiteralPath $stagedPath) { Remove-Item -LiteralPath $stagedPath }
    }
    [pscustomobject]@{ ChangedCount = $changes.Count; BackupPath = $backupPath }
}

if ($MyInvocation.InvocationName -ne '.') {
    $settings = Import-PowerShellDataFile -LiteralPath (Join-Path $PSScriptRoot '..\src\windows\dynafiler.psd1')
    $result = Merge-DynaFilerSettings -IniPath (Get-DynaFilerIniPath) -Settings $settings -Preview:$Preview
    if ($Preview) {
        Write-Host ("DynaFiler settings to apply: {0}" -f $result.ChangedCount)
    } else {
        Write-Host ("DynaFiler settings updated: {0}" -f $result.ChangedCount)
        if ($result.BackupPath) { Write-Host ("Backup: {0}" -f $result.BackupPath) }
    }
}
