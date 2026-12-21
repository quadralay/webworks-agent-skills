<#
  Windows UI Automation helpers for driving desktop applications without sending mouse
  or keyboard input. Windows PowerShell 5.1 baseline; uses System.Windows.Automation from
  .NET Framework, so nothing needs installing.

  Import it from a script (Import-Module <path>\WindowsUi.psm1) or use it through
  Invoke-WindowsUi.ps1 from WSL, Git Bash or cmd.
#>

Set-StrictMode -Version 2.0
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes, System.Drawing
# The managed client sees classic Win32 controls (buttons, check boxes, combo boxes) only
# through the client-side proxies; without them they all come back as Pane. The first
# registration in a process throws NullReferenceException and the second succeeds.
Add-Type -AssemblyName UIAutomationClientsideProviders
foreach ($attempt in 1, 2) {
  try { [System.Windows.Automation.ClientSettings]::RegisterClientSideProviderAssembly([UIAutomationClientsideProviders.UIAutomationClientSideProviders].Assembly.GetName()); break } catch { }
}

if (-not ('WindowsUiNative' -as [type])) {
  Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Runtime.InteropServices;
using System.Text;
public static class WindowsUiNative {
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  [DllImport("user32.dll")] public static extern bool GetCursorPos(out POINT p);
  [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr h, IntPtr hdc, uint flags);
  [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint msg, IntPtr w, IntPtr l);
  [DllImport("user32.dll")] public static extern bool SetProcessDpiAwarenessContext(IntPtr ctx);
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  [DllImport("user32.dll")] public static extern bool IsWindow(IntPtr h);
  [DllImport("user32.dll")] static extern IntPtr GetWindowDpiAwarenessContext(IntPtr h);
  [DllImport("user32.dll")] static extern int GetAwarenessFromDpiAwarenessContext(IntPtr c);
  [DllImport("user32.dll")] static extern IntPtr MonitorFromWindow(IntPtr h, uint flags);
  [DllImport("shcore.dll")] static extern int GetDpiForMonitor(IntPtr m, int type, out uint x, out uint y);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr h, StringBuilder s, int n);
  delegate bool EnumProc(IntPtr h, IntPtr l);
  [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc cb, IntPtr l);
  [StructLayout(LayoutKind.Sequential)] public struct POINT { public int X, Y; }
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }

  public static IntPtr[] VisibleWindows() {
    var list = new List<IntPtr>();
    EnumWindows((h, l) => { if (IsWindowVisible(h)) list.Add(h); return true; }, IntPtr.Zero);
    return list.ToArray();
  }
  public static string Title(IntPtr h) { var s = new StringBuilder(512); GetWindowText(h, s, 512); return s.ToString(); }
  public static string ClassOf(IntPtr h) { var s = new StringBuilder(256); GetClassName(h, s, 256); return s.ToString(); }
  public static uint OwnerPid(IntPtr h) { uint p; GetWindowThreadProcessId(h, out p); return p; }

  // PrintWindow renders the window itself, so it needs neither focus nor an uncovered
  // window. Flag 2 (PW_RENDERFULLCONTENT) includes DirectComposition content.
  // A DPI-unaware window draws itself at 96 DPI and Windows stretches it on a scaled
  // display, so PrintWindow gets the unstretched drawing in the top-left part of the
  // window rectangle. Returns that fraction (1.0 for DPI-aware windows).
  public static double RenderScale(IntPtr h) {
    try {
      if (GetAwarenessFromDpiAwarenessContext(GetWindowDpiAwarenessContext(h)) != 0) return 1.0;
      uint x, y;
      if (GetDpiForMonitor(MonitorFromWindow(h, 2), 0, out x, out y) == 0 && x > 0) return 96.0 / x;
    } catch (Exception) { }
    return 1.0;
  }

  // PrintWindow renders the window itself, so it needs neither focus nor an uncovered
  // window. Flag 2 (PW_RENDERFULLCONTENT) includes DirectComposition content. The PNG has
  // the pixels the app drew: a DPI-unaware window comes out at its 96-DPI size.
  public static bool Capture(IntPtr h, string path, Rectangle crop) {
    RECT r; if (!GetWindowRect(h, out r)) return false;
    int w = r.Right - r.Left, ht = r.Bottom - r.Top; if (w <= 0 || ht <= 0) return false;
    double s = RenderScale(h);
    using (var bmp = new Bitmap(w, ht)) {
      using (var g = Graphics.FromImage(bmp)) {
        IntPtr dc = g.GetHdc();
        bool ok = PrintWindow(h, dc, 2);
        g.ReleaseHdc(dc);
        if (!ok) return false;
      }
      Rectangle area;
      if (crop.Width > 0 && crop.Height > 0) {
        crop.Offset(-r.Left, -r.Top);
        area = new Rectangle((int)Math.Round(crop.X * s), (int)Math.Round(crop.Y * s), (int)Math.Round(crop.Width * s), (int)Math.Round(crop.Height * s));
      } else {
        area = new Rectangle(0, 0, (int)Math.Round(w * s), (int)Math.Round(ht * s));
      }
      area.Intersect(new Rectangle(0, 0, w, ht));
      if (area.Width <= 0 || area.Height <= 0) return false;
      using (var part = bmp.Clone(area, bmp.PixelFormat)) part.Save(path, System.Drawing.Imaging.ImageFormat.Png);
    }
    return true;
  }
}
'@
}

# Work in physical pixels, as UI Automation does. Without this, on a scaled display
# GetWindowRect reports scaled-down sizes and captures come out cropped. Fails harmlessly
# when the host has already set its awareness.
try { if (-not [WindowsUiNative]::SetProcessDpiAwarenessContext([IntPtr](-4))) { [void][WindowsUiNative]::SetProcessDPIAware() } } catch { [void][WindowsUiNative]::SetProcessDPIAware() }

if (-not ('WindowsUiInvoker' -as [type])) {
  Add-Type -ReferencedAssemblies ([System.Windows.Automation.AutomationElement].Assembly.Location), ([System.Windows.Automation.InvokePattern].Assembly.Location), ([System.Windows.Automation.AutomationIdentifier].Assembly.Location), 'WindowsBase' -TypeDefinition @'
using System;
using System.Threading;
using System.Windows.Automation;
public static class WindowsUiInvoker {
  // InvokePattern.Invoke does not return while the app shows a modal window it opened
  // (an About box, a settings dialog), and then fails after UI Automation's 20 s timeout.
  // Invoke on a background thread and report whether it returned within waitMs.
  public static bool Invoke(AutomationElement e, int waitMs) {
    Exception err = null;
    var t = new Thread(() => {
      try { ((InvokePattern)e.GetCurrentPattern(InvokePattern.Pattern)).Invoke(); }
      catch (Exception x) { err = x; }
    });
    t.IsBackground = true;
    t.Start();
    if (!t.Join(waitMs)) return false;
    if (err != null) throw err;
    return true;
  }
}
'@
}

$script:UIA = [System.Windows.Automation.AutomationElement]
$script:Scope = [System.Windows.Automation.TreeScope]

function ConvertTo-UiWindowInfo([IntPtr]$Hwnd) {
  $r = New-Object WindowsUiNative+RECT
  [void][WindowsUiNative]::GetWindowRect($Hwnd, [ref]$r)
  $ownerPid = [WindowsUiNative]::OwnerPid($Hwnd)
  $proc = Get-Process -Id $ownerPid -ErrorAction SilentlyContinue
  [pscustomobject]@{
    Hwnd        = [int64]$Hwnd
    ProcessId   = [int]$ownerPid
    ProcessName = $(if ($proc) { $proc.ProcessName } else { $null })
    Title       = [WindowsUiNative]::Title($Hwnd)
    Class       = [WindowsUiNative]::ClassOf($Hwnd)
    Left = $r.Left; Top = $r.Top; Width = $r.Right - $r.Left; Height = $r.Bottom - $r.Top
    Foreground  = ([WindowsUiNative]::GetForegroundWindow() -eq $Hwnd)
  }
}

function Test-UiSessionUsable {
  <# True when the interactive session can show and capture windows: not locked. #>
  -not (Get-Process -Name LogonUI -ErrorAction SilentlyContinue)
}

function Get-UiWindow {
  <#
    Visible top-level windows, filtered by handle, process and title (wildcards). Windows
    smaller than -MinWidth x -MinHeight (tool tips, hidden helpers) are left out.
  #>
  [CmdletBinding()]
  param(
    [int64]$Hwnd,
    [int]$ProcessId,
    [string]$ProcessName,
    [string]$Title,
    [int]$MinWidth = 1,
    [int]$MinHeight = 1
  )
  if ($Hwnd) { return ConvertTo-UiWindowInfo ([IntPtr]$Hwnd) }
  $pids = $null
  if ($ProcessName) { $pids = @(Get-Process -Name $ProcessName -ErrorAction SilentlyContinue | ForEach-Object { $_.Id }) }
  foreach ($h in [WindowsUiNative]::VisibleWindows()) {
    $p = [int][WindowsUiNative]::OwnerPid($h)
    if ($ProcessId -and $p -ne $ProcessId) { continue }
    if ($null -ne $pids -and $pids -notcontains $p) { continue }
    if ($Title -and [WindowsUiNative]::Title($h) -notlike $Title) { continue }
    $info = ConvertTo-UiWindowInfo $h
    if ($info.Width -lt $MinWidth -or $info.Height -lt $MinHeight) { continue }
    $info
  }
}

function Wait-UiWindow {
  <#
    Waits until a window matching the filter is visible (or, with -Gone, until none is),
    and returns it. Returns nothing on timeout.
  #>
  [CmdletBinding()]
  param(
    [int]$ProcessId,
    [string]$ProcessName,
    [string]$Title,
    [int]$TimeoutSec = 60,
    [int]$MinWidth = 120,
    [int]$MinHeight = 60,
    [switch]$Gone
  )
  $deadline = (Get-Date).AddSeconds($TimeoutSec)
  do {
    $found = @(Get-UiWindow -ProcessId $ProcessId -ProcessName $ProcessName -Title $Title -MinWidth $MinWidth -MinHeight $MinHeight)
    if ($Gone) { if (-not $found.Count) { return $true } }
    elseif ($found.Count) { return $found[0] }
    Start-Sleep -Milliseconds 250
  } while ((Get-Date) -lt $deadline)
  if ($Gone) { $false }
}

function Start-UiApp {
  <#
    Starts an application and waits for its first visible window (matching -Title when
    given). Refuses when a process with the same name is already running, unless
    -AllowRunning: a running copy may be someone's own, and single-instance apps hand the
    arguments to it instead of starting.
  #>
  [CmdletBinding()]
  param(
    [Parameter(Mandatory)][string]$Exe,
    [string[]]$Arguments,
    [string]$WorkingDirectory,
    [string]$Title,
    [int]$TimeoutSec = 120,
    [switch]$AllowRunning
  )
  if (-not (Test-Path -LiteralPath $Exe)) { throw "Not found: $Exe" }
  if (-not (Test-UiSessionUsable)) { throw 'The Windows session is locked; windows cannot be shown or captured.' }
  $name = [IO.Path]::GetFileNameWithoutExtension($Exe)
  $running = @(Get-Process -Name $name -ErrorAction SilentlyContinue)
  if ($running.Count -and -not $AllowRunning) { throw ("{0} is already running (pid {1})." -f $name, ($running.Id -join ',')) }
  if (-not $WorkingDirectory) { $WorkingDirectory = Split-Path -LiteralPath $Exe }
  $sw = [Diagnostics.Stopwatch]::StartNew()
  $start = @{ FilePath = $Exe; WorkingDirectory = $WorkingDirectory; PassThru = $true }
  if ($Arguments) { $start.ArgumentList = ($Arguments | ForEach-Object { if ($_ -match '\s' -and $_ -notmatch '^".*"$') { '"' + $_ + '"' } else { $_ } }) -join ' ' }
  $proc = Start-Process @start
  $win = Wait-UiWindow -ProcessId $proc.Id -Title $Title -TimeoutSec $TimeoutSec
  [pscustomobject]@{
    ProcessId = $proc.Id
    Window    = $win
    Seconds   = [math]::Round($sw.Elapsed.TotalSeconds, 1)
    Exited    = $proc.HasExited
  }
}

function Get-UiRoots([int64]$Hwnd, [int]$ProcessId, [string]$ProcessName, [string]$Title) {
  if ($Hwnd) { return , @($script:UIA::FromHandle([IntPtr]$Hwnd)) }
  , @(Get-UiWindow -ProcessId $ProcessId -ProcessName $ProcessName -Title $Title | ForEach-Object { $script:UIA::FromHandle([IntPtr]$_.Hwnd) })
}

function Get-UiPatternNames([System.Windows.Automation.AutomationElement]$Element) {
  @($Element.GetSupportedPatterns() | ForEach-Object { $_.ProgrammaticName -replace 'Identifiers\.Pattern$', '' -replace 'Pattern$', '' })
}

function ConvertTo-UiElementInfo([System.Windows.Automation.AutomationElement]$Element) {
  $c = $Element.Current
  $r = $c.BoundingRectangle
  [pscustomobject]@{
    ControlType  = $c.ControlType.ProgrammaticName -replace '^ControlType\.', ''
    Name         = $c.Name
    AutomationId = $c.AutomationId
    ClassName    = $c.ClassName
    Enabled      = $c.IsEnabled
    Patterns     = (Get-UiPatternNames $Element) -join ','
    Left = [int]$r.Left; Top = [int]$r.Top; Width = [int]$r.Width; Height = [int]$r.Height
  }
}

function Find-UiElement {
  <#
    Elements under the target windows matching every given criterion. -Name and
    -AutomationId take wildcards; -ControlType is the bare name (Button, MenuItem,
    TreeItem...). Returns AutomationElement objects; -Index picks one (0-based).
    With only -ProcessId or -ProcessName, every visible window of the process is searched,
    so menus and dialogs that open as their own windows are found too.
  #>
  [CmdletBinding()]
  param(
    [int64]$Hwnd,
    [int]$ProcessId,
    [string]$ProcessName,
    [string]$Title,
    [string]$Name,
    [string]$AutomationId,
    [string]$ControlType,
    [int]$Index = -1,
    [int]$TimeoutSec = 0
  )
  $deadline = (Get-Date).AddSeconds($TimeoutSec)
  do {
    $matched = New-Object System.Collections.Generic.List[object]
    foreach ($root in (Get-UiRoots $Hwnd $ProcessId $ProcessName $Title)) {
      foreach ($e in @($root) + @($root.FindAll($script:Scope::Descendants, [System.Windows.Automation.Condition]::TrueCondition))) {
        try {
          $c = $e.Current
          if ($Name -and $c.Name -notlike $Name) { continue }
          if ($AutomationId -and $c.AutomationId -notlike $AutomationId) { continue }
          if ($ControlType -and ($c.ControlType.ProgrammaticName -replace '^ControlType\.', '') -ne $ControlType) { continue }
          $matched.Add($e)
        } catch { }   # the element went away while we walked the tree
      }
    }
    if ($matched.Count -gt [math]::Max($Index, 0)) { break }
    if ($TimeoutSec -gt 0) { Start-Sleep -Milliseconds 250 }
  } while ((Get-Date) -lt $deadline)
  if ($Index -ge 0) { if ($matched.Count -gt $Index) { $matched[$Index] } }
  else { $matched }
}

function Get-UiTree {
  <#
    One line per element under the target windows: depth indent, control type, name,
    AutomationId and supported patterns. Use it to find selectors for Find-UiElement.
  #>
  [CmdletBinding()]
  param([int64]$Hwnd, [int]$ProcessId, [string]$ProcessName, [string]$Title, [int]$MaxDepth = 64)
  $walker = [System.Windows.Automation.TreeWalker]::RawViewWalker
  $lines = New-Object System.Collections.Generic.List[string]
  function Walk($e, [int]$depth) {
    if ($depth -gt $MaxDepth) { return }
    try {
      $i = ConvertTo-UiElementInfo $e
      $lines.Add(('{0}{1} "{2}" [{3}] {{{4}}}' -f ('  ' * $depth), $i.ControlType, $i.Name, $i.AutomationId, $i.Patterns))
    } catch { return }
    $child = $walker.GetFirstChild($e)
    while ($child) { Walk $child ($depth + 1); $child = $walker.GetNextSibling($child) }
  }
  foreach ($root in (Get-UiRoots $Hwnd $ProcessId $ProcessName $Title)) {
    $lines.Add(('# window "{0}"' -f $root.Current.Name))
    Walk $root 0
  }
  $lines
}

function Invoke-UiElement {
  <#
    Acts on an element through its UI Automation pattern, with no mouse or keyboard input.
    -Action Auto uses the first the element supports of Invoke, Toggle, SelectionItem
    (select) and ExpandCollapse (expand, or collapse when expanded). Returns the action
    taken. Invoke returns after 3 s when the app is still busy with it, which is what a
    command that opens a modal window does. Throws when the element supports none of the
    patterns; Get-UiTree lists the ones it has.
  #>
  [CmdletBinding()]
  param(
    [Parameter(Mandatory)][System.Windows.Automation.AutomationElement]$Element,
    [ValidateSet('Auto', 'Invoke', 'Toggle', 'Select', 'Expand', 'Collapse', 'Focus')][string]$Action = 'Auto'
  )
  $P = @{
    Invoke = [System.Windows.Automation.InvokePattern]::Pattern
    Toggle = [System.Windows.Automation.TogglePattern]::Pattern
    Select = [System.Windows.Automation.SelectionItemPattern]::Pattern
    Expand = [System.Windows.Automation.ExpandCollapsePattern]::Pattern
  }
  if ($Action -eq 'Auto') {
    $supported = $Element.GetSupportedPatterns()
    foreach ($k in 'Invoke', 'Toggle', 'Select', 'Expand') { if ($supported -contains $P[$k]) { $Action = $k; break } }
    if ($Action -eq 'Auto') { throw ("No Invoke, Toggle, SelectionItem or ExpandCollapse pattern on `"{0}`" (supports: {1})." -f $Element.Current.Name, ((Get-UiPatternNames $Element) -join ', ')) }
    if ($Action -eq 'Expand' -and $Element.GetCurrentPattern($P.Expand).Current.ExpandCollapseState -eq 'Expanded') { $Action = 'Collapse' }
  }
  $did = $Action
  switch ($Action) {
    'Invoke'   { if (-not [WindowsUiInvoker]::Invoke($Element, 3000)) { $did = 'Invoke (still running: the app is showing a modal window)' } }
    'Toggle'   { $Element.GetCurrentPattern($P.Toggle).Toggle() }
    'Select'   { $Element.GetCurrentPattern($P.Select).Select() }
    'Expand'   { $Element.GetCurrentPattern($P.Expand).Expand() }
    'Collapse' { $Element.GetCurrentPattern($P.Expand).Collapse() }
    'Focus'    { $Element.SetFocus() }
  }
  $did
}

function Set-UiValue {
  <# Sets a text box or other value control through ValuePattern. #>
  [CmdletBinding()]
  param([Parameter(Mandatory)][System.Windows.Automation.AutomationElement]$Element, [Parameter(Mandatory)][AllowEmptyString()][string]$Value)
  $Element.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue($Value)
}

function Save-UiCapture {
  <#
    Saves a PNG of a window, or of one element of it (-Element crops to the element's
    bounds). The window may be covered or in the background; it must not be minimized.
  #>
  [CmdletBinding()]
  param(
    [Parameter(Mandatory)][int64]$Hwnd,
    [Parameter(Mandatory)][string]$Path,
    [System.Windows.Automation.AutomationElement]$Element
  )
  $dir = Split-Path -Parent $Path
  if ($dir) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
  $crop = [System.Drawing.Rectangle]::Empty
  if ($Element) {
    $b = $Element.Current.BoundingRectangle
    $crop = New-Object System.Drawing.Rectangle ([int]$b.Left), ([int]$b.Top), ([int]$b.Width), ([int]$b.Height)
  }
  $full = [IO.Path]::GetFullPath($Path)
  if (-not [WindowsUiNative]::Capture([IntPtr]$Hwnd, $full, $crop)) { throw "Could not capture window $Hwnd (minimized, gone, or the element is outside it)." }
  $full
}

function Close-UiWindow {
  <#
    Closes a window through WindowPattern (WM_CLOSE when the window has no pattern) and
    waits for it to go. When it was the process's last window, it also waits for the
    process to exit and reports the exit code. When a new window of the process appears
    instead (a "save changes?" prompt), it reports that window and leaves it open.
  #>
  [CmdletBinding()]
  param([Parameter(Mandatory)][int64]$Hwnd, [int]$TimeoutSec = 60)
  $h = [IntPtr]$Hwnd
  $ownerPid = [int][WindowsUiNative]::OwnerPid($h)
  $proc = Get-Process -Id $ownerPid -ErrorAction SilentlyContinue
  if ($proc) { [void]$proc.Handle }   # hold a handle so ExitCode is readable after exit
  $before = @(Get-UiWindow -ProcessId $ownerPid | ForEach-Object { $_.Hwnd })
  $sw = [Diagnostics.Stopwatch]::StartNew()
  try { $script:UIA::FromHandle($h).GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).Close() }
  catch { [void][WindowsUiNative]::PostMessage($h, 0x0010, [IntPtr]::Zero, [IntPtr]::Zero) }
  $prompt = $null; $goneAt = $null
  while ($proc -and -not $proc.HasExited -and $sw.Elapsed.TotalSeconds -lt $TimeoutSec) {
    $gone = -not ([WindowsUiNative]::IsWindow($h) -and [WindowsUiNative]::IsWindowVisible($h))
    $new = @(Get-UiWindow -ProcessId $ownerPid -MinWidth 120 -MinHeight 60 | Where-Object { $before -notcontains $_.Hwnd })
    if ($gone) {
      if (-not $goneAt) { $goneAt = $sw.Elapsed.TotalSeconds }
      $left = @(Get-UiWindow -ProcessId $ownerPid -MinWidth 120 -MinHeight 60)
      if ($left.Count -or $sw.Elapsed.TotalSeconds - $goneAt -gt 10) { break }   # other windows remain: the app stays up
    } elseif ($new.Count -and $sw.Elapsed.TotalSeconds -gt 1) { $prompt = $new[0]; break }
    Start-Sleep -Milliseconds 250
  }
  $exited = [bool]($proc -and $proc.HasExited)
  [pscustomobject]@{
    Closed   = ($exited -or -not ([WindowsUiNative]::IsWindow($h) -and [WindowsUiNative]::IsWindowVisible($h)))
    Exited   = $exited
    ExitCode = $(if ($exited) { $proc.ExitCode } else { $null })
    Seconds  = [math]::Round($sw.Elapsed.TotalSeconds, 1)
    Prompt   = $prompt
  }
}

function Invoke-Reg {
  # reg.exe reports even success on stderr, which a caller's ErrorActionPreference=Stop
  # would turn into an error. Returns the exit code.
  $ErrorActionPreference = 'Continue'
  & reg.exe @args 2>&1 | Out-Null
  $LASTEXITCODE
}

function Get-UiStateHashes([string[]]$Path, [string[]]$RegistryKey) {
  # File path -> SHA1 for every file under the folders, and "registry:<key>" -> SHA1 of the
  # key's export, so a change anywhere shows as a changed entry.
  $state = @{}
  foreach ($r in @($Path)) {
    if ($r -and (Test-Path -LiteralPath $r)) {
      Get-ChildItem -LiteralPath $r -Recurse -File -Force | ForEach-Object { $state[$_.FullName] = (Get-FileHash -Algorithm SHA1 -LiteralPath $_.FullName).Hash }
    }
  }
  foreach ($k in @($RegistryKey)) {
    if (-not $k) { continue }
    $tmp = [IO.Path]::GetTempFileName()
    if ((Invoke-Reg export $k $tmp /y) -eq 0) { $state["registry:$k"] = (Get-FileHash -Algorithm SHA1 -LiteralPath $tmp).Hash }
    Remove-Item -Force -LiteralPath $tmp
  }
  $state
}

function Save-UiState {
  <#
    Saves folders and registry keys (an app's preferences, say) to -SnapshotDir so
    Restore-UiState can put them back exactly, removing what the app added. A folder or key
    that doesn't exist yet is recorded as absent and removed on restore. Registry keys are
    written as reg.exe names, such as HKCU\Software\Vendor\App.
  #>
  [CmdletBinding()]
  param([string[]]$Path = @(), [string[]]$RegistryKey = @(), [Parameter(Mandatory)][string]$SnapshotDir)
  New-Item -ItemType Directory -Force -Path $SnapshotDir | Out-Null
  $folders = for ($k = 0; $k -lt $Path.Count; $k++) {
    $full = [IO.Path]::GetFullPath($Path[$k])
    $exists = Test-Path -LiteralPath $full
    if ($exists) { robocopy $full (Join-Path $SnapshotDir "folder$k") /MIR /NFL /NDL /NJH /NJS /NP /R:1 /W:1 | Out-Null }
    [pscustomobject]@{ Index = $k; Path = $full; Exists = $exists }
  }
  $keys = for ($k = 0; $k -lt $RegistryKey.Count; $k++) {
    $exists = (Invoke-Reg export $RegistryKey[$k] (Join-Path $SnapshotDir "key$k.reg") /y) -eq 0
    [pscustomobject]@{ Index = $k; Key = $RegistryKey[$k]; Exists = $exists }
  }
  $manifest = [pscustomobject]@{ Folders = @($folders); Keys = @($keys); Hashes = (Get-UiStateHashes $Path $RegistryKey) }
  $manifest | ConvertTo-Json -Depth 4 | Set-Content -Encoding UTF8 (Join-Path $SnapshotDir 'manifest.json')
  @($manifest.Folders) + @($manifest.Keys)
}

function Restore-UiState {
  <#
    Puts back the folders and registry keys saved by Save-UiState and checks they match the
    snapshot. Returns what had changed and whether the restore matched.
  #>
  [CmdletBinding()]
  param([Parameter(Mandatory)][string]$SnapshotDir, [switch]$RemoveSnapshot)
  $manifest = Get-Content -Raw -LiteralPath (Join-Path $SnapshotDir 'manifest.json') | ConvertFrom-Json
  $paths = @($manifest.Folders | ForEach-Object { $_.Path })
  $regKeys = @($manifest.Keys | ForEach-Object { $_.Key })
  $before = @{}; $manifest.Hashes.PSObject.Properties | ForEach-Object { $before[$_.Name] = $_.Value }
  $now = Get-UiStateHashes $paths $regKeys
  $changed = @(@($now.Keys | Where-Object { $before[$_] -ne $now[$_] }) + @($before.Keys | Where-Object { -not $now.ContainsKey($_) }) | Sort-Object -Unique)
  foreach ($f in $manifest.Folders) {
    if ($f.Exists) { robocopy (Join-Path $SnapshotDir "folder$($f.Index)") $f.Path /MIR /NFL /NDL /NJH /NJS /NP /R:2 /W:1 | Out-Null }
    elseif (Test-Path -LiteralPath $f.Path) { Remove-Item -Recurse -Force -LiteralPath $f.Path }
  }
  foreach ($k in $manifest.Keys) {
    if ($now.ContainsKey("registry:$($k.Key)") -and $before["registry:$($k.Key)"] -eq $now["registry:$($k.Key)"]) { continue }
    [void](Invoke-Reg delete $k.Key /f)
    if ($k.Exists) { [void](Invoke-Reg import (Join-Path $SnapshotDir "key$($k.Index).reg")) }
  }
  $after = Get-UiStateHashes $paths $regKeys
  $ok = ($after.Count -eq $before.Count) -and -not @($after.Keys | Where-Object { $before[$_] -ne $after[$_] }).Count
  if ($RemoveSnapshot -and $ok) { Remove-Item -Recurse -Force -LiteralPath $SnapshotDir }
  [pscustomobject]@{ Changed = $changed; Restored = $ok }
}

function Get-UiInputState {
  <# The foreground window and cursor position, to show a run took neither. #>
  $p = New-Object WindowsUiNative+POINT
  [void][WindowsUiNative]::GetCursorPos([ref]$p)
  [pscustomobject]@{ Foreground = (ConvertTo-UiWindowInfo ([WindowsUiNative]::GetForegroundWindow())); CursorX = $p.X; CursorY = $p.Y }
}

Export-ModuleMember -Function Test-UiSessionUsable, Get-UiWindow, Wait-UiWindow, Start-UiApp, Find-UiElement, Get-UiTree,
  Invoke-UiElement, Set-UiValue, Save-UiCapture, Close-UiWindow, Save-UiState, Restore-UiState, Get-UiInputState
