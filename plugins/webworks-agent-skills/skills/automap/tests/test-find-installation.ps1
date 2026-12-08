<#
test-find-installation.ps1
Tests for Find-AutomapInstallation.ps1 detection: registry lookup, the
Administrator-to-CLI path change, version ordering, and the filesystem
fallback when no registry key leads to an existing CLI executable.

Dot-sources the finder (its main-flow guard prevents detection from running)
and points Find-AutomapCli at a scratch registry key under HKCU and scratch
folders under TEMP, so no ePublisher installation or administrator rights
are needed.

Usage: powershell -ExecutionPolicy Bypass -File test-find-installation.ps1
Exit code: 0 if all assertions pass, 1 otherwise.
#>

$ErrorActionPreference = 'Stop'

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path

# Import the finder's functions without running detection.
. (Join-Path $scriptDir '..\scripts\Find-AutomapInstallation.ps1')

# --- Sandbox: scratch registry hive + Program Files roots -----------------

$id = [guid]::NewGuid().ToString('N')
$regRoot = "HKCU:\Software\automap-detect-test-$id"
$hive = "$regRoot\ePublisher AutoMap"
$missingHive = "$regRoot\WOW6432Node\ePublisher AutoMap"
$work = Join-Path $env:TEMP "automap-detect-test-$id"
$fsRoot = Join-Path $work 'Program Files\WebWorks\ePublisher'
$movedRoot = Join-Path $work 'Moved'

$script:Pass = 0
$script:Fail = 0

function Reset-Sandbox {
    Remove-Item -LiteralPath $regRoot -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
    New-Item -ItemType Directory -Path $fsRoot -Force | Out-Null
}

# Creates <root>\<version>\ePublisher AutoMap with both executables and
# returns the Administrator path, as the installer records it in ExePath.
function New-Installation {
    param([string]$Root, [string]$VersionDir)

    $dir = Join-Path $Root "$VersionDir\ePublisher AutoMap"
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    New-Item -ItemType File -Path (Join-Path $dir 'WebWorks.Automap.exe') -Force | Out-Null
    New-Item -ItemType File -Path (Join-Path $dir 'WebWorks.Automap.Administrator.exe') -Force | Out-Null
    return (Join-Path $dir 'WebWorks.Automap.Administrator.exe')
}

function Set-RegistryEntry {
    param([string]$Key, [string]$ExePath, [string]$BuildVersion)

    $path = "$hive\$Key"
    New-Item -Path $path -Force | Out-Null
    if ($ExePath) { New-ItemProperty -LiteralPath $path -Name 'ExePath' -Value $ExePath -Force | Out-Null }
    if ($BuildVersion) { New-ItemProperty -LiteralPath $path -Name 'Version' -Value $BuildVersion -Force | Out-Null }
}

function Find-Sandbox {
    param([string]$Version)

    return Find-AutomapCli -RegistryHives @($hive, $missingHive) -FallbackRoots @($fsRoot) -Version $Version
}

function Get-CliPath {
    param([string]$Root, [string]$VersionDir)

    return (Join-Path $Root "$VersionDir\ePublisher AutoMap\WebWorks.Automap.exe")
}

function Assert {
    param([string]$Name, [bool]$Condition, [string]$Detail = '')

    if ($Condition) {
        $script:Pass++
        Write-Output "PASS: $Name"
    }
    else {
        $script:Fail++
        Write-Output "FAIL: $Name"
        if ($Detail) { Write-Output "      $Detail" }
    }
}

function Format-Found {
    param($Found)

    if (-not $Found) { return '(not found)' }
    return "$($Found.CliPath) (build $($Found.Build))"
}

# --- Cases -----------------------------------------------------------------

try {
    # 1. A registry key whose executable exists: its CLI path and build.
    Reset-Sandbox
    $admin = New-Installation -Root $movedRoot -VersionDir '2026.1'
    Set-RegistryEntry -Key '2026.1' -ExePath $admin -BuildVersion '26.1.4712'
    New-Installation -Root $fsRoot -VersionDir '2026.1' | Out-Null
    $found = Find-Sandbox
    Assert 'registry: CLI beside the Administrator exe' ($found -and ($found.CliPath -eq (Get-CliPath $movedRoot '2026.1'))) (Format-Found $found)
    Assert 'registry: build from Version value' ($found -and ($found.Build -eq '4712')) (Format-Found $found)

    # 2. A stale key (installation removed or moved) falls back to the
    #    filesystem scan.
    Reset-Sandbox
    Set-RegistryEntry -Key '2026.1' -ExePath (Join-Path $movedRoot '2026.1\ePublisher AutoMap\WebWorks.Automap.Administrator.exe') -BuildVersion '26.1.4712'
    New-Installation -Root $fsRoot -VersionDir '2025.1' | Out-Null
    $found = Find-Sandbox
    Assert 'stale key: filesystem install found' ($found -and ($found.CliPath -eq (Get-CliPath $fsRoot '2025.1'))) (Format-Found $found)
    Assert 'stale key: filesystem hit has no build' ($found -and (-not $found.Build)) (Format-Found $found)

    # 3. A stale key and nothing on disk: not found.
    Reset-Sandbox
    Set-RegistryEntry -Key '2026.1' -ExePath (Join-Path $movedRoot '2026.1\ePublisher AutoMap\WebWorks.Automap.Administrator.exe')
    $found = Find-Sandbox
    Assert 'stale key, nothing on disk: not found' ($null -eq $found) (Format-Found $found)

    # 4. Any registry key that leads to an existing CLI wins over the
    #    filesystem, even when a higher key is stale and the filesystem has
    #    a higher version.
    Reset-Sandbox
    Set-RegistryEntry -Key '2026.1' -ExePath (Join-Path $movedRoot '2026.1\ePublisher AutoMap\WebWorks.Automap.Administrator.exe')
    $admin = New-Installation -Root $movedRoot -VersionDir '2025.1'
    Set-RegistryEntry -Key '2025.1' -ExePath $admin -BuildVersion '25.1.4652'
    New-Installation -Root $fsRoot -VersionDir '2026.1' | Out-Null
    $found = Find-Sandbox
    Assert 'stale higher key: next registry key wins' ($found -and ($found.CliPath -eq (Get-CliPath $movedRoot '2025.1'))) (Format-Found $found)

    # 5. No registry hive at all: the highest filesystem version.
    Reset-Sandbox
    New-Installation -Root $fsRoot -VersionDir '2025.1' | Out-Null
    New-Installation -Root $fsRoot -VersionDir '2026.1' | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $fsRoot '2027.1') | Out-Null
    $found = Find-Sandbox
    Assert 'no registry: highest filesystem version with a CLI' ($found -and ($found.CliPath -eq (Get-CliPath $fsRoot '2026.1'))) (Format-Found $found)

    # 6. A key without ExePath is ignored, and the filesystem is scanned.
    Reset-Sandbox
    Set-RegistryEntry -Key '2026.1' -BuildVersion '26.1.4712'
    New-Installation -Root $fsRoot -VersionDir '2026.1' | Out-Null
    $found = Find-Sandbox
    Assert 'key without ExePath: filesystem install found' ($found -and ($found.CliPath -eq (Get-CliPath $fsRoot '2026.1'))) (Format-Found $found)

    # 7. -Version applies to the fallback scan too.
    Reset-Sandbox
    Set-RegistryEntry -Key '2025.1' -ExePath (Join-Path $movedRoot '2025.1\ePublisher AutoMap\WebWorks.Automap.Administrator.exe')
    New-Installation -Root $fsRoot -VersionDir '2025.1' | Out-Null
    New-Installation -Root $fsRoot -VersionDir '2026.1' | Out-Null
    $found = Find-Sandbox -Version '2025.1'
    Assert '-Version: fallback honors the version' ($found -and ($found.CliPath -eq (Get-CliPath $fsRoot '2025.1'))) (Format-Found $found)
}
finally {
    Remove-Item -LiteralPath $regRoot -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
}

# --- Results ---------------------------------------------------------------

Write-Output ''
Write-Output "Results: $($script:Pass) passed, $($script:Fail) failed"

if ($script:Fail -eq 0) { exit 0 } else { exit 1 }
