---
name: windows-ui-automation
description: >
  Drive a Windows desktop application from an agent session (WSL, Git Bash, cmd or
  PowerShell) through Windows UI Automation, with no mouse or keyboard input: start an
  app, wait for a window, read its control tree, click buttons and menu items, expand
  tree nodes, type into fields, save PNG screenshots of a window, menu, dialog or single
  control, close the app, and save and restore the app's preference folders or registry
  keys around a run. Use for GUI smoke tests, scripted checks of a dialog's contents, and
  screenshots for documentation or online help. Windows only.
---

# windows-ui-automation

`scripts/Invoke-WindowsUi.ps1` does one action per call and prints JSON. It wraps
`scripts/WindowsUi.psm1`, which scripts can import to use the same functions directly.
Both use `System.Windows.Automation` from .NET Framework under Windows PowerShell 5.1, so
nothing needs installing.

## Run an action

```bash
powershell.exe -NoProfile -ExecutionPolicy Bypass -File '<skill-dir>\scripts\Invoke-WindowsUi.ps1' <action> [options]
```

Give Windows paths (`wslpath -w` from WSL). Exit code 0 is success, 1 nothing matched or
the action failed (the message is on stderr), 2 bad arguments or a locked session.

- `launch -Exe <path> [-Arguments <string>] [-Title <wildcard>] [-AllowRunning]`: starts
  the app and waits for its first window, or the first whose title matches. It refuses
  when the app is already running, unless `-AllowRunning`: a running copy may be someone's
  own, and a single-instance app hands the arguments to it instead.
- `windows [window filter]`: visible top-level windows with handle, process, title, class,
  size and whether each has the foreground.
- `wait [window filter] [-Gone]`: waits for a matching window to appear, or with `-Gone`
  to disappear.
- `tree <window filter> [-MaxDepth n] [-OutFile path]`: one line per element, with control
  type, name, AutomationId and supported patterns. Read it to choose selectors.
- `find <window filter> <selector>`: matching elements with patterns and screen bounds.
- `invoke <window filter> <selector> [-Pattern Auto|Invoke|Toggle|Select|Expand|Collapse|Focus]`:
  `Auto` uses the first the element supports of Invoke, Toggle, SelectionItem and
  ExpandCollapse. A command that opens a modal dialog returns after 3 s with `Action`
  "Invoke (still running...)"; wait for the dialog next.
- `set-value <window filter> <selector> -Value <text>`: sets a text field.
- `capture <window filter> [selector] -OutFile <png>`: the window, or only the selected
  element's area of it.
- `close <window filter>`: closes the window and waits for it to go, and for the app to
  exit when it was the app's last window. A prompt that appears instead is reported in
  `Prompt` and left open.
- `snapshot [-Path <folders>] [-RegistryKey <keys>] -SnapshotDir <dir>` and
  `restore -SnapshotDir <dir>`: save an app's preferences before a run and put them back
  exactly afterwards; `restore` lists what the app changed and checks the result.
  Registry keys use reg.exe names (`HKCU\Software\Vendor\App`).
- `state`: the foreground window and the cursor position.

Window filter: `-Hwnd`, or `-ProcessId` / `-ProcessName` (no `.exe`) with an optional
`-Title` wildcard. Without `-Title`, element searches cover every visible window of the
process, so drop-down menus and dialogs, which are windows of their own, are found too.

Selector: `-Name` and `-AutomationId` (wildcards), `-ControlType` (the bare name from
`tree`: `Button`, `MenuItem`, `TreeItem`, `DataItem`...), `-Index` (0-based) when several
match. `-TimeoutSec` (default 30) is how long to wait for a match.

Lists (`-Path`, `-RegistryKey`) are separated with `;`, because `powershell.exe -File`
passes `a,b` as one string.

## A typical sequence

```bash
W() { powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$S" "$@"; }
W snapshot -Path 'C:\Users\me\AppData\Local\Vendor\App' -SnapshotDir 'C:\temp\app-prefs'
W launch -Exe 'C:\Program Files\Vendor\App\App.exe' -Arguments 'C:\temp\sample.proj' -Title '*sample*'
W invoke -ProcessName App -ControlType MenuItem -Name Help -Pattern Expand
W capture -ProcessName App -Title 'Help*' -OutFile 'C:\temp\shots\help-menu.png'
W invoke -ProcessName App -ControlType MenuItem -Name 'About*'
W wait -ProcessName App -Title 'About*'
W capture -ProcessName App -Title 'About*' -OutFile 'C:\temp\shots\about.png'
W close -ProcessName App -Title 'About*'
W close -ProcessName App -Title '*sample*'
W restore -SnapshotDir 'C:\temp\app-prefs'
```

Find a menu's popup title, and whether it is a separate window, with `windows` after
expanding the menu.

## Screenshots

- Captures use `PrintWindow`, so the window may be behind other windows; it must not be
  minimized. Each window is captured on its own: an open drop-down menu is a separate
  window from the main one.
- A capture shows whatever the app shows: recent-file lists, user names, licence details,
  other projects. Before a documentation run, set the app's state (sample project, recent
  files) inside a `snapshot`/`restore` pair, and look at every PNG before sharing it.
- A DPI-unaware app draws at 96 DPI and Windows enlarges it on a scaled display; its
  captures are the 96-DPI drawing, which is sharper than the enlarged screen image.

## What it needs and what it touches

- A logged-in, unlocked Windows session; the windows appear on that desktop.
- No action sends mouse or keyboard input. Expanding a menu, and opening or closing some
  windows, can still give the app the foreground, so keys someone types at that moment
  go to the app. Use `state` before and after to see whether it happened, and don't run
  while another job is driving the same desktop.
- Some controls expose no pattern (`tree` shows `{}`); they can't be worked this way.
- Close only windows the run opened.
