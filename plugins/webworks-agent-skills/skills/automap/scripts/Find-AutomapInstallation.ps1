<#
.SYNOPSIS
Detects the WebWorks ePublisher AutoMap CLI installation on Windows.

.DESCRIPTION
Searches the Windows registry (64-bit and 32-bit hives). Each version key's
ExePath names the AutoMap Administrator executable; the result is normalized
to the CLI executable (WebWorks.Automap.exe) beside it. When no registry key
leads to a CLI executable that exists (no keys, or only keys left behind by
a removed or moved installation), it looks for the CLI executable in the
default Program Files locations.

When multiple versions are installed, the highest version wins; on a version
tie the 64-bit installation is preferred.

Requires Windows PowerShell 5.1 or later. Invoke with:
  powershell -ExecutionPolicy Bypass -File Find-AutomapInstallation.ps1

.PARAMETER Version
Detect a specific installed version (e.g. 2024.1) instead of the latest.

.PARAMETER ShowBuild
Additionally print the build number (from the registry Version value) on a
second line: "Build: 4712". Filesystem-detected installations have no build
number and print nothing extra.

.OUTPUTS
On success, prints the full Windows path to WebWorks.Automap.exe.

.NOTES
Exit codes:
  0 - AutoMap CLI found
  1 - AutoMap not found (or invalid arguments)

Use -Verbose for detection diagnostics (written to the verbose stream).
#>
[CmdletBinding()]
param(
    [string]$Version,
    [switch]$ShowBuild
)

Set-StrictMode -Version 2.0

# Registry hives, in tie-break preference order (64-bit first).
$registryHives = @(
    'HKLM:\SOFTWARE\WebWorks\ePublisher AutoMap',
    'HKLM:\SOFTWARE\WOW6432Node\WebWorks\ePublisher AutoMap'
)

# Filesystem fallback roots, in tie-break preference order.
$fallbackRoots = @(
    'C:\Program Files\WebWorks\ePublisher',
    'C:\Program Files (x86)\WebWorks\ePublisher'
)

function ConvertTo-SortableVersion {
    param([string]$Name)
    # Version directory / registry key names look like "2026.1".
    try { return [version]$Name } catch { return [version]'0.0' }
}

function ConvertTo-CliPath {
    param([string]$ExePath)
    # Registry ExePath records the Administrator executable; the CLI
    # executable lives beside it without the ".Administrator" segment.
    if ($ExePath -match '\.Administrator\.exe$') {
        return $ExePath -replace '\.Administrator\.exe$', '.exe'
    }
    return $ExePath
}

# Registry candidates: one per version key with an ExePath value.
function Get-RegistryCandidates {
    param([string[]]$Hives, [string]$Version)

    $candidates = @()
    for ($hiveIndex = 0; $hiveIndex -lt $Hives.Count; $hiveIndex++) {
        $hive = $Hives[$hiveIndex]
        Write-Verbose "Querying registry path: $hive"

        if (-not (Test-Path -LiteralPath $hive)) {
            Write-Verbose "Registry path not present: $hive"
            continue
        }

        foreach ($key in Get-ChildItem -LiteralPath $hive) {
            $keyVersion = $key.PSChildName
            if ($Version -and ($keyVersion -ne $Version)) { continue }

            $props = Get-ItemProperty -LiteralPath $key.PSPath
            $exePath = $null
            $buildNumber = $null
            if ($props.PSObject.Properties['ExePath']) { $exePath = [string]$props.ExePath }
            if ($props.PSObject.Properties['Version']) {
                # Version value looks like "26.1.4712"; build is the last fragment.
                $fragments = ([string]$props.Version).Split('.')
                $buildNumber = $fragments[$fragments.Count - 1]
            }
            if (-not $exePath) {
                Write-Verbose "No ExePath value under $($key.PSPath); skipping"
                continue
            }

            Write-Verbose "Found $keyVersion -> $exePath"
            $candidates += [pscustomobject]@{
                SortKey      = ConvertTo-SortableVersion $keyVersion
                HivePriority = $hiveIndex
                CliPath      = ConvertTo-CliPath $exePath
                Build        = $buildNumber
            }
        }
    }
    return $candidates
}

# Filesystem candidates: <root>\<n.n...>\ePublisher AutoMap\WebWorks.Automap.exe.
function Get-FilesystemCandidates {
    param([string[]]$Roots, [string]$Version)

    $candidates = @()
    for ($rootIndex = 0; $rootIndex -lt $Roots.Count; $rootIndex++) {
        $root = $Roots[$rootIndex]
        Write-Verbose "Checking: $root"

        if (-not (Test-Path -LiteralPath $root)) { continue }

        foreach ($dir in Get-ChildItem -LiteralPath $root -Directory) {
            if ($dir.Name -notmatch '^[0-9]+\.[0-9]+') { continue }
            if ($Version -and ($dir.Name -ne $Version)) { continue }

            $cliPath = Join-Path $dir.FullName 'ePublisher AutoMap\WebWorks.Automap.exe'
            Write-Verbose "Found $($dir.Name) -> $cliPath"
            $candidates += [pscustomobject]@{
                SortKey      = ConvertTo-SortableVersion $dir.Name
                HivePriority = $rootIndex
                CliPath      = $cliPath
                Build        = $null
            }
        }
    }
    return $candidates
}

# Highest version first; on a version tie the earlier hive or root (64-bit)
# wins. Returns the first candidate whose CLI executable exists, or $null.
function Select-ExistingCli {
    param([object[]]$Candidates)

    $ordered = @($Candidates) | Sort-Object -Property @{Expression = 'SortKey'; Descending = $true },
                                                      @{Expression = 'HivePriority'; Descending = $false }
    foreach ($candidate in $ordered) {
        if (Test-Path -LiteralPath $candidate.CliPath -PathType Leaf) { return $candidate }
        Write-Verbose "CLI executable does not exist: $($candidate.CliPath)"
    }
    return $null
}

# Returns the detected installation as @{ CliPath; Build }, or $null. The
# registry is authoritative; the filesystem is scanned only when no registry
# key leads to an existing CLI executable.
function Find-AutomapCli {
    param([string[]]$RegistryHives, [string[]]$FallbackRoots, [string]$Version)

    $found = Select-ExistingCli @(Get-RegistryCandidates -Hives $RegistryHives -Version $Version)
    if ($found) { return $found }

    Write-Verbose 'No registry key leads to an existing CLI executable; trying filesystem...'
    return Select-ExistingCli @(Get-FilesystemCandidates -Roots $FallbackRoots -Version $Version)
}

# Dot-source this file to import its functions (e.g. from the test harness)
# without running detection.
if ($MyInvocation.InvocationName -ne '.') {
    $found = Find-AutomapCli -RegistryHives $registryHives -FallbackRoots $fallbackRoots -Version $Version
    if ($found) {
        Write-Output $found.CliPath
        if ($ShowBuild -and $found.Build) {
            Write-Output "Build: $($found.Build)"
        }
        exit 0
    }

    [Console]::Error.WriteLine('[ERROR] AutoMap installation not found')
    exit 1
}
