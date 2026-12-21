<#
  Drives ePublisher Designer's Style Designer through UI Automation and MSAA, with no
  mouse or keyboard input: pick a style type, a style, a tab and a Properties category,
  set a property or option by its label and read it back, and capture the Style Designer
  or one panel of it. Built on the windows-ui-automation plugin's WindowsUi.psm1, which
  Import-StyleDesignerDependency loads.

  Invoke-StyleDesignerShots.ps1 runs a whole screenshot job from a JSON file; import this
  module to drive Style Designer step by step.
#>

Set-StrictMode -Version 2.0

function Import-StyleDesignerDependency {
  <#
    Imports WindowsUi.psm1 from the windows-ui-automation plugin: -Path when given, else the
    copy beside this plugin in a repository checkout, else the newest installed copy in the
    Claude Code plugin cache.
  #>
  param([string]$Path)
  if (-not $Path) {
    $plugins = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..\..\..'))   # plugins\ or cache\<marketplace>\<plugin>
    $candidates = @(
      (Join-Path $plugins 'windows-ui-automation\skills\windows-ui-automation\scripts\WindowsUi.psm1')
      @(Get-ChildItem -Directory -ErrorAction SilentlyContinue (Join-Path (Split-Path $plugins) 'windows-ui-automation') |
          Sort-Object { try { [version]$_.Name } catch { [version]'0.0' } } -Descending |
          ForEach-Object { Join-Path $_.FullName 'skills\windows-ui-automation\scripts\WindowsUi.psm1' })
    )
    $Path = $candidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
    if (-not $Path) { throw 'WindowsUi.psm1 not found: install the windows-ui-automation plugin, or pass its path.' }
  }
  Import-Module $Path -Global -Force
  $Path
}

$script:Session = $null
$script:TabRoot = @{
  'Properties'        = 'mPropertyEditorPanel'
  'Options'           = 'mOptionsGrid'
  'Target Properties' = 'mTargetPropertyEditorPanel'
  'Target Options'    = 'mTargetOptionsGrid'
}
$script:Types = 'Paragraph', 'Character', 'Table', 'Page', 'Graphic', 'Marker'

function Find-DesignerExe {
  <# The newest installed ePublisher Designer. #>
  $found = @(Get-ChildItem -ErrorAction SilentlyContinue -Path 'C:\Program Files\WebWorks\ePublisher\*\ePublisher Designer\WebWorks.ePublisherDesigner.exe', 'C:\Program Files (x86)\WebWorks\ePublisher\*\ePublisher Designer\WebWorks.ePublisherDesigner.exe')
  $best = $found | Sort-Object { try { [version](Split-Path -Leaf (Split-Path (Split-Path $_.FullName))) } catch { [version]'0.0' } } -Descending | Select-Object -First 1
  if (-not $best) { throw 'No installed ePublisher Designer found; pass its path.' }
  $best.FullName
}

function Get-DesignerRelease {
  <#
    The release a Designer build reads and writes projects as (2027.1, say): from the
    installation folder name, or for a build in a source checkout from
    PublisherProApplication.cs. $null when neither says.
  #>
  param([Parameter(Mandatory)][string]$Exe)
  if ($Exe -match '\\ePublisher\\(\d{4}\.\d+)\\') { return $Matches[1] }
  $dir = Split-Path -Parent $Exe
  for ($k = 0; $k -lt 5 -and $dir; $k++) {
    $src = Join-Path $dir 'PublisherProApplication.cs'
    if (Test-Path -LiteralPath $src) {
      if ((Get-Content -Raw -LiteralPath $src) -match 'PREVIOUS_VERSION_DIRECTORY_NAMES\s*=\s*new\s+string\[\]\s*\{\s*"([^"]+)"') { return $Matches[1] }
      return $null
    }
    $dir = Split-Path -Parent $dir
  }
  $null
}

function Connect-StyleDesigner {
  <# Points the other functions at a running Designer (its process id). #>
  param([Parameter(Mandatory)][int]$ProcessId)
  $w = Wait-UiWindow -ProcessId $ProcessId -Title '* - WebWorks ePublisher Designer' -TimeoutSec 60
  if (-not $w) { throw "No Designer project window in process $ProcessId." }
  $script:Session = [pscustomobject]@{ ProcessId = $ProcessId; Hwnd = $w.Hwnd; Root = [System.Windows.Automation.AutomationElement]::FromHandle([IntPtr]$w.Hwnd) }
  $script:Session
}

function Get-SdSession { if (-not $script:Session) { throw 'Call Connect-StyleDesigner first.' }; $script:Session }

function Find-SdElement {
  # Elements under the Designer main window (or -Under), by AutomationId, name and control
  # type; on-screen ones only unless -IncludeOffscreen. Waits up to -TimeoutSec for one.
  param([string]$AutomationId, [string]$Name, [string]$ControlType, [System.Windows.Automation.AutomationElement]$Under, [int]$TimeoutSec = 10, [switch]$IncludeOffscreen, [switch]$All)
  $root = if ($Under) { $Under } else { (Get-SdSession).Root }
  $conds = New-Object System.Collections.Generic.List[System.Windows.Automation.Condition]
  if ($AutomationId) { $conds.Add((New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::AutomationIdProperty, $AutomationId))) }
  if ($ControlType) { $conds.Add((New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::$ControlType))) }
  $cond = switch ($conds.Count) { 0 { [System.Windows.Automation.Condition]::TrueCondition } 1 { $conds[0] } default { New-Object System.Windows.Automation.AndCondition($conds.ToArray()) } }
  $deadline = (Get-Date).AddSeconds($TimeoutSec)
  do {
    $hits = @($root.FindAll([System.Windows.Automation.TreeScope]::Descendants, $cond) | Where-Object {
        try { ($IncludeOffscreen -or -not $_.Current.IsOffscreen) -and (-not $Name -or $_.Current.Name -eq $Name -or $_.Current.Name -like $Name) } catch { $false } })
    if ($hits.Count) { if ($All) { return $hits } else { return $hits[0] } }
    Start-Sleep -Milliseconds 250
  } while ((Get-Date) -lt $deadline)
  if (-not $All) { throw ("Style Designer has no element {0}{1}{2}." -f $(if ($ControlType) { "$ControlType " }), $(if ($Name) { "`"$Name`" " }), $(if ($AutomationId) { "[$AutomationId]" })) }
}

function Get-SdAccItem([System.Windows.Automation.AutomationElement]$Element, [string]$Item, [string]$DefaultAction, [int]$MaxDepth = 8) {
  @(Get-UiAccessible -Element $Element -Item $Item -MaxDepth $MaxDepth -Raw | Where-Object { -not $DefaultAction -or [WindowsUiMsaa]::DefaultAction($_) -eq $DefaultAction }) | Select-Object -First 1
}

function Invoke-DesignerScan {
  <#
    Project > Scan All Documents, then waits for the "Scanning documents" window to close.
    Style Designer lists a document's styles only once the project has been scanned.
  #>
  param([int]$TimeoutSec = 600)
  $s = Get-SdSession
  [void](Invoke-UiElement -Element (Find-SdElement -ControlType MenuItem -Name 'Project') -Action Expand)
  $item = Find-UiElement -ProcessId $s.ProcessId -ControlType MenuItem -Name 'Scan All Documents' -Index 0 -TimeoutSec 10
  if (-not $item) { throw 'No Project > Scan All Documents menu item.' }
  [void](Invoke-UiElement -Element $item -Action Invoke)
  [void](Wait-UiWindow -ProcessId $s.ProcessId -Title 'Scanning documents' -TimeoutSec 10 -MinWidth 1 -MinHeight 1)
  if (-not (Wait-UiWindow -ProcessId $s.ProcessId -Title 'Scanning documents' -Gone -TimeoutSec $TimeoutSec -MinWidth 1 -MinHeight 1)) { throw "Scanning took over $TimeoutSec s." }
}

function Open-StyleDesigner {
  <# Opens Style Designer (the toolbar button) unless it is open; returns its window element. #>
  $sd = Find-SdElement -ControlType Window -Name 'Style Designer:*' -TimeoutSec 0 -All
  if ($sd) { return $sd[0] }
  [void](Invoke-UiElement -Element (Find-SdElement -ControlType Button -Name 'Style Designer') -Action Invoke)
  Find-SdElement -ControlType Window -Name 'Style Designer:*' -TimeoutSec 30
}

function Get-StyleDesignerWindow { Find-SdElement -ControlType Window -Name 'Style Designer:*' }

function Select-StyleType {
  <# Shows a style type's styles: Paragraph, Character, Table, Page, Graphic or Marker. #>
  param([Parameter(Mandatory)][string]$Type)
  $label = ($Type -replace '\s*Styles?$', '') + ' Styles'
  $bar = Find-SdElement -AutomationId mExplorerBar
  $btn = Get-SdAccItem $bar $label 'Press' 2
  if (-not $btn) { throw "No style type '$Type'; the types are $($script:Types -join ', ')." }
  [void](Invoke-UiAccessible -Item $btn)
  # The bar reports the shown type as a DataItem with AutomationId SelectedGroup<n>.
  $deadline = (Get-Date).AddSeconds(10)
  do {
    $now = @(Find-SdElement -ControlType DataItem -Under $bar -TimeoutSec 0 -All | Where-Object { $_.Current.AutomationId -like 'SelectedGroup*' } | ForEach-Object { $_.Current.Name })
    if ($now -contains $label) { return $label }
    Start-Sleep -Milliseconds 250
  } while ((Get-Date) -lt $deadline)
  throw "Style type is still '$($now -join ',')' after selecting '$label'."
}

function Get-StyleTree { Find-SdElement -AutomationId mRuleTree }

function Select-Style {
  <#
    Selects a style in the shown type's style tree by name, or by '/'-separated path for a
    nested style. Fails when it isn't selected afterwards.
  #>
  param([Parameter(Mandatory)][string]$Style)
  $tree = Get-StyleTree
  $item = Get-SdAccItem $tree $Style
  if (-not $item) {
    $names = @(Get-UiAccessible -Element $tree -MaxDepth 8 | Where-Object { $_.Role -eq 'outline item' } | ForEach-Object { $_.Path })
    throw ("No style '{0}'. This type has: {1}. A style a document uses appears only after a scan." -f $Style, ($names -join ', '))
  }
  $r = Select-UiAccessible -Item $item
  if (-not $r.Selected) { throw "Style '$Style' did not become selected (state $($r.State))." }
  $r.Path
}

function Select-StyleTab {
  <# Shows Properties, Options, Target Properties or Target Options. #>
  param([Parameter(Mandatory)][ValidateSet('Properties', 'Options', 'Target Properties', 'Target Options')][string]$Tab)
  $t = Find-SdElement -ControlType TabItem -Name $Tab
  [void](Invoke-UiElement -Element $t -Action Select)
  [void](Find-SdElement -AutomationId $script:TabRoot[$Tab] -TimeoutSec 10)
  $Tab
}

function Get-ShownTab {
  foreach ($t in $script:TabRoot.Keys) { if (Find-SdElement -AutomationId $script:TabRoot[$t] -TimeoutSec 0 -All) { return $t } }
  throw 'No Style Designer tab is shown.'
}

function Select-PropertyCategory {
  <# Shows a Properties or Target Properties category: Font, Margin, HTML... #>
  param([Parameter(Mandatory)][string]$Category)
  $tab = Get-ShownTab
  if ($tab -notlike '*Properties') { throw "Categories belong to the Properties tabs; $tab is shown." }
  $list = Find-SdElement -AutomationId mCategoryControl -Under (Find-SdElement -AutomationId $script:TabRoot[$tab])
  $item = Get-SdAccItem $list $Category
  if (-not $item) { throw ("No category '{0}'; the categories are: {1}." -f $Category, ((Get-UiAccessible -Element $list -MaxDepth 2 | Where-Object { $_.Role -eq 'outline item' } | ForEach-Object { $_.Name }) -join ', ')) }
  $r = Select-UiAccessible -Item $item
  if (-not $r.Selected) { throw "Category '$Category' did not become selected." }
  $Category
}

function Find-PropertyEditor([string]$Label, [string]$Group) {
  $tab = Get-ShownTab
  $panel = Find-SdElement -AutomationId mPanelContainer -Under (Find-SdElement -AutomationId $script:TabRoot[$tab])
  if ($Group) { $panel = Find-SdElement -ControlType Group -Name $Group -Under $panel }
  $ed = $null
  foreach ($l in @($Label, "$($Label.TrimEnd(':')):") | Select-Object -Unique) { $ed = Find-UiLabeledElement -Container $panel -Label $l; if ($ed) { break } }
  if (-not $ed) {
    $labels = @($panel.FindAll([System.Windows.Automation.TreeScope]::Descendants, (New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::Text))) | ForEach-Object { $_.Current.Name })
    throw ("No property '{0}' in this category. Its labels are: {1}." -f $Label, ($labels -join ', '))
  }
  $ed
}

function Get-ComboChoice([System.Windows.Automation.AutomationElement]$Combo) {
  # The display texts of a drop-down's items, from its MSAA list, and which is selected.
  @(Get-UiAccessible -Element $Combo -MaxDepth 2 | Where-Object { $_.Path -like 'List/*' } | ForEach-Object { [pscustomobject]@{ Text = $_.Name; Selected = $_.Selected } })
}

function Set-ComboPart([System.Windows.Automation.AutomationElement]$Combo, [string]$Value) {
  # A drop-down takes its data value (bold); setting the display text (Bold) through
  # ValuePattern is ignored without an error. So a value that matches an item's display
  # text presses that item through MSAA, and anything else is set as the data value and
  # must read back unchanged.
  $items = Get-ComboChoice $Combo
  $hit = $items | Where-Object { $_.Text -ceq $Value } | Select-Object -First 1
  if (-not $hit) { $hit = $items | Where-Object { $_.Text -eq $Value } | Select-Object -First 1 }
  if ($hit) {
    $acc = Get-SdAccItem $Combo "List/$($hit.Text)"
    [void](Invoke-UiAccessible -Item $acc)
    Start-Sleep -Milliseconds 300
    $now = Get-ComboChoice $Combo | Where-Object { $_.Selected } | Select-Object -First 1
    return [pscustomobject]@{ Data = (Get-UiValue $Combo); Display = $(if ($now) { $now.Text }); Ok = ($now -and $now.Text -eq $hit.Text) }
  }
  Set-UiValue -Element $Combo -Value $Value
  Start-Sleep -Milliseconds 300
  $data = Get-UiValue $Combo
  $now = Get-ComboChoice $Combo | Where-Object { $_.Selected } | Select-Object -First 1
  $ok = $data -ceq $Value
  if (-not $ok -and $items.Count) { $ok = $false; $script:ChoiceHint = 'The items are: ' + (($items | ForEach-Object { $_.Text }) -join ', ') + '.' }
  [pscustomobject]@{ Data = $data; Display = $(if ($now) { $now.Text }); Ok = $ok }
}

function ConvertTo-RgbHex([string]$Text) {
  if ($Text -match 'R=(\d+),\s*G=(\d+),\s*B=(\d+)') { return ('#{0:X2}{1:X2}{2:X2}' -f [int]$Matches[1], [int]$Matches[2], [int]$Matches[3]) }
  if ($Text -match '^#?([0-9A-Fa-f]{6})$') { return '#' + $Matches[1].ToUpper() }
  $null
}

function Set-StyleProperty {
  <#
    Sets the property beside -Label in the shown Properties or Target Properties category
    (pass -Group, the box's caption, when two boxes have the label) and reads it back.
    -Value is what the screen shows or the stored value: a drop-down item's text (Bold) or
    its data value (bold); for a size with a unit, '14pt' sets Custom, 14 and pt; a colour
    as #RRGGBB. An empty value puts the property back to inherited. Returns a read-back
    record; throws when the read-back differs.
  #>
  param([Parameter(Mandatory)][string]$Label, [Parameter(Mandatory)][AllowEmptyString()][string]$Value, [string]$Group)
  $ed = Find-PropertyEditor $Label $Group
  $parts = @(Get-UiValuePart $ed)
  $id = { param($p) $p.Current.AutomationId }
  $before = ($parts | ForEach-Object { Get-UiValue $_ }) -join ' | '
  $script:ChoiceHint = $null
  $num = $parts | Where-Object { (& $id $_) -eq 'mEditControl' } | Select-Object -First 1
  $unit = $parts | Where-Object { (& $id $_) -eq 'mUnitCombo' } | Select-Object -First 1
  $choice = $parts | Where-Object { (& $id $_) -eq 'mComboEditor' } | Select-Object -First 1
  $display = $null
  if ($num -and $unit -and $Value -match '^\s*(-?\d+(?:\.\d+)?)\s*([A-Za-z%]*)\s*$') {
    $n = $Matches[1]; $u = $Matches[2]
    if ($choice -and (Get-ComboChoice $choice | Where-Object { $_.Text -eq 'Custom' })) { [void](Set-ComboPart $choice 'Custom') }
    Set-UiValue -Element $num -Value $n
    if ($u) { [void](Set-ComboPart $unit $u) }
    Start-Sleep -Milliseconds 300
    $data = '{0}{1}' -f (Get-UiValue $num), (Get-UiValue $unit)
    $ok = ((Get-UiValue $num) -eq $n) -and (-not $u -or (Get-UiValue $unit) -eq $u)
  } elseif ($Value -eq '') {
    # Empty puts the property back to inherited (the inherit menu isn't reachable).
    foreach ($p in $parts) { if ($p.Current.ControlType -eq [System.Windows.Automation.ControlType]::Edit -or $p.Current.ControlType -eq [System.Windows.Automation.ControlType]::ComboBox) { Set-UiValue -Element $p -Value '' } }
    Start-Sleep -Milliseconds 300
    $data = ($parts | ForEach-Object { Get-UiValue $_ }) -join ''
    $ok = $data -eq '' -or $data -eq '%custom%'
  } else {
    $target = if ($choice -and -not $num) { $choice } else { $parts[0] }
    if ($parts.Count -gt 1 -and -not $choice) { throw ("'{0}' has {1} parts ({2}); this script sets one value, a size with a unit, or a drop-down." -f $Label, $parts.Count, (($parts | ForEach-Object { & $id $_ }) -join ', ')) }
    if ($target.Current.ControlType -eq [System.Windows.Automation.ControlType]::ComboBox) {
      $r = Set-ComboPart $target $Value; $data = $r.Data; $display = $r.Display; $ok = $r.Ok
    } else {
      $vp = $target.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern)
      if ($vp.Current.IsReadOnly) { throw "'$Label' can't be set through UI Automation (a style picker, say); set it in the project before the run." }
      Set-UiValue -Element $target -Value $Value
      Start-Sleep -Milliseconds 300
      $data = Get-UiValue $target
      $hex = ConvertTo-RgbHex $Value
      $ok = ($data -ceq $Value) -or ($hex -and (ConvertTo-RgbHex $data) -eq $hex)
    }
  }
  $rec = [pscustomobject]@{ Label = $Label; Group = $Group; Value = $Value; Before = $before; ReadBack = $data; Display = $display; Ok = [bool]$ok }
  if (-not $rec.Ok) { throw ("Read-back failed for '{0}': set '{1}', read back '{2}'{3}. {4}" -f $Label, $Value, $data, $(if ($display) { " (shows '$display')" }), $script:ChoiceHint) }
  $rec
}

function Find-OptionRow([System.Windows.Automation.AutomationElement]$Grid, [string]$Option) {
  # The option's MSAA Value cell (it reads as the text on screen) and UIA Value cell (it
  # reads as the stored value).
  $items = @(Get-UiAccessible -Element $Grid -MaxDepth 3 -Raw)
  for ($k = 0; $k -lt $items.Count - 1; $k++) {
    if ([WindowsUiMsaa]::Name($items[$k]) -eq 'Name' -and [WindowsUiMsaa]::Value($items[$k]) -eq $Option -and [WindowsUiMsaa]::Name($items[$k + 1]) -eq 'Value') {
      $row = Find-SdElement -ControlType DataItem -Name $Option -Under $Grid -IncludeOffscreen
      $cell = @($row.FindAll([System.Windows.Automation.TreeScope]::Children, [System.Windows.Automation.Condition]::TrueCondition)) | Where-Object { $_.Current.Name -eq 'Value' } | Select-Object -First 1
      return [pscustomobject]@{ Acc = $items[$k + 1]; Cell = $cell }
    }
  }
  $names = for ($k = 0; $k -lt $items.Count; $k++) { if ([WindowsUiMsaa]::Name($items[$k]) -eq 'Name') { [WindowsUiMsaa]::Value($items[$k]) } }
  throw ("No option '{0}'. The options are: {1}." -f $Option, (@($names | Where-Object { $_ }) -join ', '))
}

function Set-StyleOption {
  <#
    Sets an option on the shown Options or Target Options tab and reads it back. A
    drop-down option takes the text the grid shows (Enabled, Hashed (16 char)); its cell is
    opened and the item chosen through MSAA. A text option takes any text. Returns a
    read-back record; throws when the read-back differs.
  #>
  param([Parameter(Mandatory)][string]$Option, [Parameter(Mandatory)][AllowEmptyString()][string]$Value)
  $tab = Get-ShownTab
  if ($tab -notlike '*Options') { throw "Options are on the Options tabs; $tab is shown." }
  $grid = Find-SdElement -AutomationId $script:TabRoot[$tab]
  $row = Find-OptionRow $grid $Option
  $before = '{0} ({1})' -f [WindowsUiMsaa]::Value($row.Acc), (Get-UiValue $row.Cell)
  if ($row.Cell.Current.ControlType -eq [System.Windows.Automation.ControlType]::ComboBox) {
    # UIA can't open a grid drop-down or choose in it, and a stored value the grid doesn't
    # know raises modal Data Error boxes; MSAA edits the cell, opens it and chooses.
    [void](Invoke-UiAccessible -Item $row.Acc)                    # Edit
    Start-Sleep -Milliseconds 300
    $open = Get-SdAccItem $grid '*' 'Open' 1
    if ($open) { [void](Invoke-UiAccessible -Item $open); Start-Sleep -Milliseconds 300 }
    # The choices are the in-place combo box's List/<text> items, two levels down.
    $items = @(Get-UiAccessible -Element $grid -MaxDepth 2 | Where-Object { $_.Path -like 'List/*' })
    $hit = $items | Where-Object { $_.Name -ceq $Value } | Select-Object -First 1
    if (-not $hit) { $hit = $items | Where-Object { $_.Name -eq $Value } | Select-Object -First 1 }
    if (-not $hit) { throw ("'{0}' isn't a choice for '{1}'. Give the text the grid shows: {2}." -f $Value, $Option, (($items | ForEach-Object { $_.Name }) -join ', ')) }
    [void](Invoke-UiAccessible -Item (Get-SdAccItem $grid "List/$($hit.Name)" 'Select' 2))
  } else {
    Set-UiValue -Element $row.Cell -Value $Value
  }
  Start-Sleep -Milliseconds 400
  $row = Find-OptionRow $grid $Option
  $display = [WindowsUiMsaa]::Value($row.Acc); $data = Get-UiValue $row.Cell
  $rec = [pscustomobject]@{ Label = $Option; Group = $null; Value = $Value; Before = $before; ReadBack = $data; Display = $display; Ok = ($display -eq $Value -or $data -ceq $Value) }
  if (-not $rec.Ok) { throw ("Read-back failed for option '{0}': set '{1}', the grid shows '{2}' (stored '{3}')." -f $Option, $Value, $display, $data) }
  $rec
}

function Reset-StyleFocus {
  <#
    Gives the selected style the focus, so no field is highlighted or left in edit mode in
    the next capture; an option cell's edit is committed by it.
  #>
  param([Parameter(Mandatory)][string]$Style)
  # accSelect alone leaves keyboard focus where it was when the style is already selected,
  # so a caret stays in the last edited field; move focus to the tree itself first.
  $tree = Get-StyleTree
  $tree.SetFocus()
  $item = Get-SdAccItem $tree $Style
  if ($item) { [void](Select-UiAccessible -Item $item) }
  Start-Sleep -Milliseconds 300
  # The focus is the tree or one of its items.
  $focused = [System.Windows.Automation.AutomationElement]::FocusedElement
  $walker = [System.Windows.Automation.TreeWalker]::ControlViewWalker
  $e = $focused; $inTree = $false
  for ($k = 0; $e -and $k -lt 4; $k++) {
    if ([System.Windows.Automation.Automation]::Compare($e, $tree)) { $inTree = $true; break }
    $e = $walker.GetParent($e)
  }
  if (-not $inTree) {
    throw ("Focus didn't move to the style tree; it is on '{0}' ({1})." -f $(if ($focused) { $focused.Current.Name }), $(if ($focused) { $focused.Current.AutomationId }))
  }
}

function Save-StyleDesignerShot {
  <#
    Saves a PNG of the Style Designer or one part of it:
      designer        the whole Designer window
      style-designer  the Style Designer document (default)
      styles          the style-type bar and style tree
      editor          the tabs and what the shown tab holds
      panel           the shown tab's content: a Properties category panel or an options grid
      categories      the Properties category list
      <AutomationId>  any element of the Style Designer, by its AutomationId
  #>
  param([Parameter(Mandatory)][string]$Path, [string]$Target = 'style-designer')
  $s = Get-SdSession
  $sd = Get-StyleDesignerWindow
  $el = switch ($Target) {
    'designer'       { $null }
    'style-designer' { $sd }
    'styles'         { Find-SdElement -AutomationId mRuleSetControl -Under $sd }
    'editor'         { Find-SdElement -AutomationId mEditorPanel -Under $sd }
    'panel'          { $tab = Get-ShownTab; if ($tab -like '*Options') { Find-SdElement -AutomationId $script:TabRoot[$tab] -Under $sd } else { Find-SdElement -AutomationId mPanelContainer -Under (Find-SdElement -AutomationId $script:TabRoot[$tab] -Under $sd) } }
    'categories'     { Find-SdElement -AutomationId mCategoryControl -Under $sd }
    default          { Find-SdElement -AutomationId $Target -Under $sd }
  }
  $file = Save-UiCapture -Hwnd $s.Hwnd -Path $Path -Element $el
  $img = [System.Drawing.Image]::FromFile($file)
  try { [pscustomobject]@{ File = $file; Width = $img.Width; Height = $img.Height } } finally { $img.Dispose() }
}

Export-ModuleMember -Function Import-StyleDesignerDependency, Find-DesignerExe, Get-DesignerRelease, Connect-StyleDesigner, Invoke-DesignerScan,
  Open-StyleDesigner, Select-StyleType, Select-Style, Select-StyleTab, Select-PropertyCategory, Set-StyleProperty, Set-StyleOption,
  Reset-StyleFocus, Save-StyleDesignerShot
