<#
.SYNOPSIS
  Takes Style Designer screenshots unattended, from a JSON job file.

.DESCRIPTION
  Saves Designer's preferences, copies the job's project to a work copy, opens it in
  Designer, scans it, and for each shot picks a style type, style, tab and category, sets
  and reads back any values, and saves a PNG. Then it closes Designer without saving,
  deletes the work copy, puts the preferences back and checks them. The source project is
  never opened or changed.

  The job file is UTF-8 JSON (values with non-ASCII text survive it, where command-line
  arguments from WSL don't):

    {
      "project": "C:\\path\\to\\project.wep",
      "designer": "C:\\Program Files\\WebWorks\\ePublisher\\2027.1\\ePublisher Designer\\WebWorks.ePublisherDesigner.exe",
      "scan": true,
      "windowSize": { "width": 1280, "height": 900 },
      "shots": [
        { "name": "heading1-font", "type": "Paragraph", "style": "Heading 1",
          "tab": "Properties", "category": "Font", "capture": "style-designer",
          "set": [ { "label": "Weight", "value": "Bold" } ] }
      ]
    }

  "designer" defaults to the newest installed Designer, "scan" to true, "windowSize" to
  1280 x 900 (the size captures of the whole window come out). A shot's type, style, tab
  and category default to the previous shot's. "capture" is style-designer (default),
  designer, styles, editor, panel, categories or an AutomationId. In "set", "label" is the
  field label on a Properties tab (add "group", the box caption, when two boxes share it)
  or the option name on an Options tab; "value" is the text the screen shows or the
  stored value. Values set in one shot stay set for later shots.

  Writes <OutDir>\<name>.png per shot and <OutDir>\run.json with the timings, the read-back
  log and the preference check.

  Exit code: 0 all shots taken and read back; 1 a step or read-back failed (Designer is
  still closed and preferences restored); 2 refused to start (session locked, someone
  using the desktop, Designer already running, a snapshot left by an unfinished run).

.EXAMPLE
  powershell.exe -NoProfile -ExecutionPolicy Bypass -File Invoke-StyleDesignerShots.ps1 -Job C:\docs\shots\font.json -OutDir C:\docs\shots\font
#>
[CmdletBinding()]
param(
  [Parameter(Mandatory)][string]$Job,
  [string]$OutDir,
  [int]$MinIdleSec = 60,
  [switch]$KeepWorkCopy,
  [string]$WindowsUiModule
)

$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = New-Object Text.UTF8Encoding $false
Import-Module (Join-Path $PSScriptRoot 'StyleDesigner.psm1') -Force
[void](Import-StyleDesignerDependency -Path $WindowsUiModule)

function Refuse([string]$Message) { [Console]::Error.WriteLine($Message); exit 2 }
function Get-Prop($o, [string]$name, $default = $null) { if ($o -and $o.PSObject.Properties[$name] -and $null -ne $o.$name) { $o.$name } else { $default } }

$Job = [IO.Path]::GetFullPath($Job)
$spec = [IO.File]::ReadAllText($Job, [Text.Encoding]::UTF8) | ConvertFrom-Json
$source = [IO.Path]::GetFullPath((Get-Prop $spec 'project'))
if (-not (Test-Path -LiteralPath $source)) { Refuse "No project at $source." }
$exe = Get-Prop $spec 'designer'; if (-not $exe) { $exe = Find-DesignerExe }
if (-not (Test-Path -LiteralPath $exe)) { Refuse "No Designer at $exe." }
if (-not $OutDir) { $OutDir = Join-Path (Split-Path $Job) ([IO.Path]::GetFileNameWithoutExtension($Job)) }
$OutDir = [IO.Path]::GetFullPath($OutDir)
$sourceDir = Split-Path -Parent $source
if (($OutDir + '\').StartsWith($sourceDir + '\', [StringComparison]::OrdinalIgnoreCase)) { Refuse "OutDir $OutDir is inside the project folder; the work copy would copy itself. Choose a folder outside it." }
$size = Get-Prop $spec 'windowSize'
$width = [int](Get-Prop $size 'width' 1280); $height = [int](Get-Prop $size 'height' 900)
$shots = @(Get-Prop $spec 'shots' @())
if (-not $shots.Count) { Refuse 'The job has no shots.' }

# Preflight: these runs take the foreground, so start only on an idle, unlocked desktop.
if (-not (Test-UiSessionUsable)) { Refuse 'The Windows session is locked.' }
$idle = Get-UiIdleSeconds
if ($idle -lt $MinIdleSec) { Refuse "Someone used the desktop $idle s ago (under $MinIdleSec s). Run when the desktop is idle: Designer takes the foreground while it runs." }
$running = @(Get-Process -Name WebWorks.ePublisherDesigner -ErrorAction SilentlyContinue)
if ($running.Count) { Refuse "Designer is already running (pid $($running.Id -join ',')); it may be someone's. Close it first." }
$snap = Join-Path $OutDir '.prefs-snapshot'
if (Test-Path -LiteralPath $snap) { Refuse "A preferences snapshot from an unfinished run is at $snap. Put it back first: Invoke-WindowsUi.ps1 restore -SnapshotDir '$snap'." }

New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$total = [Diagnostics.Stopwatch]::StartNew()
$log = [ordered]@{ Job = $Job; Project = $source; Designer = $exe; Started = (Get-Date).ToString('s'); InputBefore = (Get-UiInputState); Steps = @(); ReadBack = @(); Shots = @(); Error = $null }
$steps = New-Object System.Collections.Generic.List[object]
$readBack = New-Object System.Collections.Generic.List[object]
$taken = New-Object System.Collections.Generic.List[object]
function Step([string]$Shot, [string]$What, [scriptblock]$Do) {
  $sw = [Diagnostics.Stopwatch]::StartNew()
  try { $r = & $Do; $steps.Add([pscustomobject]@{ Shot = $Shot; Step = $What; Seconds = [math]::Round($sw.Elapsed.TotalSeconds, 2); Ok = $true }); $r }
  catch { $steps.Add([pscustomobject]@{ Shot = $Shot; Step = $What; Seconds = [math]::Round($sw.Elapsed.TotalSeconds, 2); Ok = $false; Error = $_.Exception.Message }); throw }
}

$prefRoots = @('ePublisherPro', 'ePublisherExpress', 'ePublisher Platform') | ForEach-Object { Join-Path $env:LOCALAPPDATA "WebWorks\$_" }
$work = Join-Path $OutDir ('work\' + (Split-Path -Leaf $sourceDir))
$workWep = Join-Path $work (Split-Path -Leaf $source)
$app = $null
$failed = $false
try {
  Step '' 'save preferences' { Save-UiState -Path $prefRoots -SnapshotDir $snap | Out-Null }
  Step '' 'copy project' {
    if (Test-Path -LiteralPath $work) { Remove-Item -Recurse -Force -LiteralPath $work }
    robocopy $sourceDir $work /E /XD Output 'Output.*' Logs /NFL /NDL /NJH /NJS /NP | Out-Null
    if ($LASTEXITCODE -ge 8) { throw "Copying $sourceDir failed (robocopy $LASTEXITCODE)." }
    # Open as this Designer's release so no upgrade prompt stops the run.
    $release = Get-DesignerRelease $exe
    if ($release) { $x = New-Object xml; $x.PreserveWhitespace = $true; $x.Load($workWep); $x.DocumentElement.SetAttribute('RuntimeVersion', $release); $x.Save($workWep) }
  }
  $app = Step '' 'launch Designer' { Start-UiApp -Exe $exe -Arguments "`"$workWep`"" -Title "$([IO.Path]::GetFileNameWithoutExtension($workWep)) - *" -TimeoutSec 180 }
  if (-not $app.Window) { throw 'Designer did not open the project window.' }
  [void](Connect-StyleDesigner -ProcessId $app.ProcessId)
  $log.Window = Step '' 'size window' { Set-UiWindowSize -Hwnd $app.Window.Hwnd -Width $width -Height $height }
  if (Get-Prop $spec 'scan' $true) { Step '' 'scan documents' { Invoke-DesignerScan } }
  Step '' 'open Style Designer' { [void](Open-StyleDesigner) }

  $type = 'Paragraph'; $style = $null; $tab = 'Properties'; $category = $null
  $shownType = $null; $shownStyle = $null; $shownTab = $null; $shownCategory = $null
  for ($k = 0; $k -lt $shots.Count; $k++) {
    $s = $shots[$k]
    $name = Get-Prop $s 'name' ('shot{0:D2}' -f ($k + 1))
    $newType = Get-Prop $s 'type' $type
    if ($newType -ne $type) { $style = $null; $category = $null }
    $type = $newType; $style = Get-Prop $s 'style' $style; $tab = Get-Prop $s 'tab' $tab; $category = Get-Prop $s 'category' $category
    if (-not $style) { throw "Shot '$name' names no style." }
    if ($type -ne $shownType) { Step $name "type $type" { [void](Select-StyleType $type) }; $shownType = $type; $shownStyle = $null }
    if ($style -ne $shownStyle) { Step $name "style $style" { [void](Select-Style $style) }; $shownStyle = $style; $shownCategory = $null }
    if ($tab -ne $shownTab) { Step $name "tab $tab" { [void](Select-StyleTab $tab) }; $shownTab = $tab; $shownCategory = $null }
    if ($tab -like '*Properties' -and $category -and $category -ne $shownCategory) { Step $name "category $category" { [void](Select-PropertyCategory $category) }; $shownCategory = $category }
    # A category belongs to the Properties tabs only; Options shots record none.
    $shownCat = if ($tab -like '*Properties') { $category } else { $null }
    foreach ($v in @(Get-Prop $s 'set' @())) {
      $label = Get-Prop $v 'label'; $value = [string](Get-Prop $v 'value' '')
      $rec = Step $name "set $label" {
        if ($tab -like '*Options') { Set-StyleOption -Option $label -Value $value } else { Set-StyleProperty -Label $label -Value $value -Group (Get-Prop $v 'group') }
      }
      $readBack.Add([pscustomobject]@{ Shot = $name; Type = $type; Style = $style; Tab = $tab; Category = $shownCat; Label = $rec.Label; Group = $rec.Group; Value = $rec.Value; Before = $rec.Before; ReadBack = $rec.ReadBack; Display = $rec.Display; Ok = $rec.Ok })
    }
    Step $name 'reset focus' { Reset-StyleFocus $style }
    $shot = Step $name 'capture' { Save-StyleDesignerShot -Path (Join-Path $OutDir "$name.png") -Target (Get-Prop $s 'capture' 'style-designer') }
    $taken.Add([pscustomobject]@{ Name = $name; Type = $type; Style = $style; Tab = $tab; Category = $shownCat; File = $shot.File; Width = $shot.Width; Height = $shot.Height })
  }
} catch {
  $failed = $true
  $log.Error = $_.Exception.Message
  [Console]::Error.WriteLine("FAILED: $($_.Exception.Message)")
} finally {
  $proc = if ($app) { Get-Process -Id $app.ProcessId -ErrorAction SilentlyContinue }
  if ($proc -and -not $proc.HasExited) {
    try {
      Step '' 'close without saving' {
        $main = Get-UiWindow -ProcessId $app.ProcessId -Title '* - WebWorks ePublisher Designer' | Select-Object -First 1
        $r = Close-UiWindow -Hwnd $main.Hwnd -TimeoutSec 30
        if ($r.Prompt) {
          $no = Find-UiElement -Hwnd $r.Prompt.Hwnd -ControlType Button -Name 'No' -Index 0 -TimeoutSec 5
          if (-not $no) { throw "Designer asked '$($r.Prompt.Title)' with no No button." }
          [void](Invoke-UiElement -Element $no -Action Invoke)
        }
        if (-not (Wait-UiWindow -ProcessId $app.ProcessId -Gone -TimeoutSec 60 -MinWidth 1 -MinHeight 1)) { throw 'Designer did not exit.' }
      }
    } catch {
      $failed = $true
      Stop-Process -Id $app.ProcessId -Force -ErrorAction SilentlyContinue   # never saved: the No answer or the kill both leave the work copy as copied
      Wait-Process -Id $app.ProcessId -Timeout 30 -ErrorAction SilentlyContinue
    }
  }
  if (Test-Path -LiteralPath (Join-Path $snap 'manifest.json')) {
    $restore = Step '' 'restore preferences' { Restore-UiState -SnapshotDir $snap -RemoveSnapshot }
    $leftovers = @(Get-ChildItem -Recurse -File -Filter RecentProjects.pref -Path $prefRoots -ErrorAction SilentlyContinue | Where-Object { (Get-Content -Raw -LiteralPath $_.FullName) -match [regex]::Escape($work) } | ForEach-Object { $_.FullName })
    $log.Preferences = [pscustomobject]@{ Changed = $restore.Changed; Restored = $restore.Restored; WorkCopyInRecentProjects = $leftovers }
    if (-not $restore.Restored -or $leftovers.Count) { $failed = $true; [Console]::Error.WriteLine("PREFERENCES NOT RESTORED: the snapshot is kept at $snap.") }
  }
  if (-not $KeepWorkCopy -and (Test-Path -LiteralPath $work)) { Remove-Item -Recurse -Force -LiteralPath (Split-Path $work) }
  $log.Steps = $steps; $log.ReadBack = $readBack; $log.Shots = $taken
  $log.InputAfter = Get-UiInputState
  $log.Seconds = [math]::Round($total.Elapsed.TotalSeconds, 1)
  $log.Ok = -not $failed
  [IO.File]::WriteAllText((Join-Path $OutDir 'run.json'), ($log | ConvertTo-Json -Depth 6), (New-Object Text.UTF8Encoding $false))
}

'{0} shot(s) in {1} s; {2} value(s) read back; preferences restored: {3}' -f $taken.Count, $log.Seconds, @($readBack | Where-Object { $_.Ok }).Count, $(if ($log.Contains('Preferences')) { $log.Preferences.Restored } else { 'n/a' })
foreach ($t in $taken) { '  {0}.png {1}x{2}  {3} / {4} / {5}{6}' -f $t.Name, $t.Width, $t.Height, $t.Type, $t.Style, $t.Tab, $(if ($t.Category) { " / $($t.Category)" }) }
foreach ($r in $readBack) { '  read-back {0}: {1} = "{2}" -> stored "{3}"{4}' -f $r.Shot, $r.Label, $r.Value, $r.ReadBack, $(if ($r.Display) { ", shows `"$($r.Display)`"" }) }
"Log: $(Join-Path $OutDir 'run.json')"
if ($failed) { exit 1 }
exit 0
