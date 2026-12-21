<#
.SYNOPSIS
  Drive a Windows desktop application through UI Automation, one action per call.

.DESCRIPTION
  Each call does one action and writes JSON to stdout (text for "tree"). No action moves
  the mouse or types keys: controls are worked through their UI Automation patterns and
  screenshots are taken with PrintWindow, so the target window may sit behind others.

  Actions:
    launch    -Exe [-Arguments] [-Title] [-AllowRunning]   start an app, wait for its window
    windows   [window filter]                              list visible top-level windows
    wait      [window filter] [-Gone]                      wait for a window to appear or go
    tree      window filter [-MaxDepth] [-OutFile]         dump the element tree
    find      window filter + element selector             list matching elements
    invoke    window filter + element selector [-Pattern]  invoke/toggle/select/expand it
    set-value window filter + element selector -Value      type into a value control
    capture   window filter [+ element selector] -OutFile  save a PNG of the window/element
    close     window filter                                close the window (and wait for the
                                                           app to exit if it was its last)
    snapshot  [-Path <folders>] [-RegistryKey <keys>] -SnapshotDir
                                                           save an app's preferences
    restore   -SnapshotDir                                 put them back and verify
    state                                                  foreground window and cursor

  Lists (-Path, -RegistryKey) are separated with ';'.

  Window filter: -Hwnd, or -ProcessId / -ProcessName with optional -Title (wildcards).
  Element selector: -Name and -AutomationId (wildcards), -ControlType (Button, MenuItem,
  TreeItem...), -Index (0-based, default 0 for actions on one element).

  Exit code: 0 done, 1 nothing matched or the action failed, 2 bad arguments or the
  session is locked.

.EXAMPLE
  powershell.exe -NoProfile -ExecutionPolicy Bypass -File Invoke-WindowsUi.ps1 launch -Exe C:\Windows\System32\notepad.exe
  powershell.exe -NoProfile -ExecutionPolicy Bypass -File Invoke-WindowsUi.ps1 invoke -ProcessName notepad -ControlType MenuItem -Name Help
  powershell.exe -NoProfile -ExecutionPolicy Bypass -File Invoke-WindowsUi.ps1 capture -ProcessName notepad -OutFile C:\temp\notepad.png
#>
[CmdletBinding()]
param(
  [Parameter(Mandatory, Position = 0)]
  [ValidateSet('launch', 'windows', 'wait', 'tree', 'find', 'invoke', 'set-value', 'capture', 'close', 'snapshot', 'restore', 'state')]
  [string]$Action,
  [int64]$Hwnd,
  [int]$ProcessId,
  [string]$ProcessName,
  [string]$Title,
  [string]$Name,
  [string]$AutomationId,
  [string]$ControlType,
  [int]$Index = 0,
  [ValidateSet('Auto', 'Invoke', 'Toggle', 'Select', 'Expand', 'Collapse', 'Focus')][string]$Pattern = 'Auto',
  [string]$Value,
  [string]$Exe,
  [string[]]$Arguments,
  [string]$WorkingDirectory,
  [switch]$AllowRunning,
  [switch]$Gone,
  [string]$OutFile,
  [string[]]$Path,
  [string[]]$RegistryKey,
  [string]$SnapshotDir,
  [int]$MaxDepth = 64,
  [int]$TimeoutSec = 30
)

$ErrorActionPreference = 'Stop'
# powershell.exe -File passes "a,b" as one string, so lists are also accepted as "a;b".
$Path = @($Path | ForEach-Object { $_ -split ';' } | Where-Object { $_ })
$RegistryKey = @($RegistryKey | ForEach-Object { $_ -split ';' } | Where-Object { $_ })
Import-Module (Join-Path $PSScriptRoot 'WindowsUi.psm1') -Force
[Console]::OutputEncoding = New-Object Text.UTF8Encoding $false

function Out-Json($o) { $o | ConvertTo-Json -Depth 5 -Compress:$false }
function Fail([string]$Message, [int]$Code = 1) { [Console]::Error.WriteLine($Message); exit $Code }

$window = @{ Hwnd = $Hwnd; ProcessId = $ProcessId; ProcessName = $ProcessName; Title = $Title }
$hasWindow = $Hwnd -or $ProcessId -or $ProcessName -or $Title
$hasSelector = $Name -or $AutomationId -or $ControlType

function Resolve-Element {
  if (-not $hasWindow) { Fail 'Give a window filter: -Hwnd, -ProcessId, -ProcessName or -Title.' 2 }
  if (-not $hasSelector) { Fail 'Give an element selector: -Name, -AutomationId or -ControlType.' 2 }
  $e = Find-UiElement @window -Name $Name -AutomationId $AutomationId -ControlType $ControlType -Index $Index -TimeoutSec $TimeoutSec
  if (-not $e) { Fail ("No element matched Name='{0}' AutomationId='{1}' ControlType='{2}' Index={3} within {4} s." -f $Name, $AutomationId, $ControlType, $Index, $TimeoutSec) }
  $e
}
function Resolve-Window {
  if (-not $hasWindow) { Fail 'Give a window filter: -Hwnd, -ProcessId, -ProcessName or -Title.' 2 }
  if ($Hwnd) { return Get-UiWindow -Hwnd $Hwnd }
  $w = Wait-UiWindow -ProcessId $ProcessId -ProcessName $ProcessName -Title $Title -TimeoutSec $TimeoutSec
  if (-not $w) { Fail 'No visible window matched the filter.' }
  $w
}
function Describe([System.Windows.Automation.AutomationElement]$e) {
  $c = $e.Current
  [pscustomobject]@{ ControlType = ($c.ControlType.ProgrammaticName -replace '^ControlType\.', ''); Name = $c.Name; AutomationId = $c.AutomationId }
}

try {
  switch ($Action) {
    'launch' {
      if (-not $Exe) { Fail 'launch needs -Exe.' 2 }
      if (-not (Test-UiSessionUsable)) { Fail 'The Windows session is locked; windows cannot be shown or captured.' 2 }
      $r = Start-UiApp -Exe $Exe -Arguments $Arguments -WorkingDirectory $WorkingDirectory -Title $Title -TimeoutSec $TimeoutSec -AllowRunning:$AllowRunning
      Out-Json $r
      if (-not $r.Window) { exit 1 }
    }
    'windows' { Out-Json @(Get-UiWindow @window) }
    'wait' {
      $r = Wait-UiWindow -ProcessId $ProcessId -ProcessName $ProcessName -Title $Title -TimeoutSec $TimeoutSec -Gone:$Gone
      if ($Gone) { Out-Json @{ Gone = [bool]$r }; if (-not $r) { exit 1 } }
      elseif ($r) { Out-Json $r } else { Fail "No matching window within $TimeoutSec s." }
    }
    'tree' {
      if (-not $hasWindow) { Fail 'Give a window filter.' 2 }
      $lines = Get-UiTree @window -MaxDepth $MaxDepth
      if ($OutFile) { $lines | Set-Content -Encoding UTF8 $OutFile; Out-Json @{ OutFile = (Resolve-Path $OutFile).Path; Elements = $lines.Count } }
      else { $lines }
    }
    'find' {
      if (-not $hasWindow) { Fail 'Give a window filter.' 2 }
      $all = @(Find-UiElement @window -Name $Name -AutomationId $AutomationId -ControlType $ControlType -TimeoutSec $TimeoutSec)
      if (-not $all.Count) { Fail 'No element matched.' }
      Out-Json @($all | ForEach-Object { $c = $_.Current; $r = $c.BoundingRectangle
          [pscustomobject]@{ ControlType = ($c.ControlType.ProgrammaticName -replace '^ControlType\.', ''); Name = $c.Name; AutomationId = $c.AutomationId
            Enabled = $c.IsEnabled; Patterns = (($_.GetSupportedPatterns() | ForEach-Object { $_.ProgrammaticName -replace 'Identifiers\.Pattern$', '' -replace 'Pattern$', '' }) -join ',')
            Left = [int]$r.Left; Top = [int]$r.Top; Width = [int]$r.Width; Height = [int]$r.Height } })
    }
    'invoke' {
      $e = Resolve-Element
      $d = Describe $e   # before invoking: reads from the element wait while a modal call is pending
      $did = Invoke-UiElement -Element $e -Action $Pattern
      Out-Json ([pscustomobject]@{ Action = $did; Element = $d })
    }
    'set-value' {
      if ($null -eq $Value) { Fail 'set-value needs -Value.' 2 }
      $e = Resolve-Element
      Set-UiValue -Element $e -Value $Value
      Out-Json ([pscustomobject]@{ Action = 'SetValue'; Element = (Describe $e) })
    }
    'capture' {
      if (-not $OutFile) { Fail 'capture needs -OutFile.' 2 }
      $w = Resolve-Window
      $e = if ($hasSelector) { Resolve-Element } else { $null }
      $file = Save-UiCapture -Hwnd $w.Hwnd -Path $OutFile -Element $e
      Out-Json ([pscustomobject]@{ OutFile = $file; Window = $w.Title; Element = $(if ($e) { Describe $e } else { $null }) })
    }
    'close' {
      $w = Resolve-Window
      $r = Close-UiWindow -Hwnd $w.Hwnd -TimeoutSec $TimeoutSec
      Out-Json $r
      if (-not $r.Closed) { exit 1 }
    }
    'snapshot' {
      if (-not ($Path -or $RegistryKey) -or -not $SnapshotDir) { Fail 'snapshot needs -Path or -RegistryKey, and -SnapshotDir.' 2 }
      Out-Json @(Save-UiState -Path $Path -RegistryKey $RegistryKey -SnapshotDir $SnapshotDir)
    }
    'restore' {
      if (-not $SnapshotDir) { Fail 'restore needs -SnapshotDir.' 2 }
      $r = Restore-UiState -SnapshotDir $SnapshotDir -RemoveSnapshot
      Out-Json $r
      if (-not $r.Restored) { exit 1 }
    }
    'state' { Out-Json (Get-UiInputState) }
  }
} catch {
  Fail $_.Exception.Message
}
exit 0
