---
name: style-designer-screenshots
description: >
  Take documentation screenshots of ePublisher Designer's Style Designer unattended:
  open a work copy of a project, pick a style type (Paragraph, Character, Table, Page,
  Graphic, Marker) and a style by name, show the Properties, Options, Target Properties
  or Target Options tab and a Properties category, set a property or option through the
  UI and read it back, and save PNGs of the Style Designer or one panel at a fixed size,
  with Designer's preferences put back afterwards. Use for epublisher-docs and online-help
  screenshots of Style Designer. Windows only; needs the windows-ui-automation plugin.
---

# style-designer-screenshots

`scripts/Invoke-StyleDesignerShots.ps1` runs a whole screenshot job from a JSON file and
cleans up after itself. `scripts/StyleDesigner.psm1` has the steps as functions for a
job the script doesn't cover. Both import `WindowsUi.psm1` from the
**windows-ui-automation** plugin (`/plugin install windows-ui-automation@webworks-agent-skills`);
pass `-WindowsUiModule <path>` if it isn't found.

## Version in Use

Unmarked content is true for every ePublisher version from 2024.1 on. Before you answer from content with a version marker, such as `(2026.1+)`, `(2026.1.4788+)`, or `(through 2025.1)`, find the version in use and apply the marker as the epublisher skill's `references/version-compatibility.md` says.

## Before a run

- The Windows session is logged in and unlocked, and **nobody is using the desktop**.
  Designer takes the foreground for the whole run, and clicks or keys from the person at
  the desk land in Designer (a wrong value, a changed tab) or Designer's land in their
  window. Setup takes about 30 s, and each shot 10–40 s (one that sets a colour, up to
  90 s), so seven shots take about 5 minutes. When the desktop is someone's, ask them
  first, give that estimate, and have them keep off the keyboard and mouse until you say
  the run is finished.
- The script refuses to start until there has been no keyboard or mouse input for
  `-MinIdleSec` (default 60) seconds. When the person has agreed and is waiting,
  `-MinIdleSec 10` starts it as soon as they let go.
- Nothing else drives the desktop meanwhile: no Word, FrameMaker or GUI-test runs.
- Designer is not running. The script refuses otherwise: an open Designer may be
  someone's work.
- The styles you want are in the project's documents. Styles appear in Style Designer
  after a scan, which the script does unless the job says `"scan": false`.

## Run a job

Write the job as a UTF-8 JSON file (non-ASCII values reach Designer intact this way; as
command-line arguments from WSL they don't):

```json
{
  "project": "C:\\docs\\sample\\sample.wep",
  "windowSize": { "width": 1280, "height": 900 },
  "shots": [
    { "name": "heading1-font", "type": "Paragraph", "style": "Heading 1",
      "tab": "Properties", "category": "Font" },
    { "name": "heading1-options", "tab": "Options" },
    { "name": "heading1-bold", "tab": "Properties", "category": "Font", "capture": "panel",
      "set": [ { "label": "Weight", "value": "Bold" }, { "label": "Size", "value": "18pt" } ] },
    { "name": "code-target-options", "type": "Character", "style": "Code", "tab": "Target Options",
      "set": [ { "label": "Citation", "value": "Enabled" } ] }
  ]
}
```

```bash
powershell.exe -NoProfile -ExecutionPolicy Bypass -File '<skill-dir>\scripts\Invoke-StyleDesignerShots.ps1' -Job 'C:\docs\shots\style-designer.json' -OutDir 'C:\docs\shots\style-designer'
```

It writes `<name>.png` per shot and `run.json` (step timings, the read-back of every value
set, the preferences check), and prints a summary. Exit 0: every shot taken and every
value read back. Exit 1: a step or read-back failed; Designer was still closed and the
preferences put back. Exit 2: it refused to start, and the message says why.

Job fields:

- `project`: the `.wep` to photograph. It is copied to `<OutDir>\work\` (without
  `Output`, `Output.*` and `Logs`), and only the copy is opened; the copy is never saved
  and is deleted afterwards (`-KeepWorkCopy` keeps it). `OutDir` can't be inside the
  project folder.
- `designer`: the `WebWorks.ePublisherDesigner.exe` to use; default, the newest installed
  under `C:\Program Files*\WebWorks\ePublisher\`. The work copy's `RuntimeVersion` is set
  to that Designer's release so it opens without an upgrade prompt.
- `windowSize`: the Designer window size, in the pixels captures come out in. Designer
  is not DPI-aware, so captures are its 96-DPI drawing whatever the display scaling, and
  the same job gives the same capture sizes on any machine with the same docking layout.
- `scan`: `false` skips Project > Scan All Documents.
- Per shot: `name` (the PNG name), `type`, `style` (a nested style as `Parent/Child`),
  `tab` (`Properties`, `Options`, `Target Properties`, `Target Options`), `category` (on
  the two Properties tabs: Font, Margin, HTML...), `capture` and `set`. `type`, `style`,
  `tab` and `category` carry over from the shot before.
- `capture`: `style-designer` (default, the Style Designer document), `designer` (the
  whole window), `styles` (type bar and style tree), `editor` (tabs and their content),
  `panel` (the shown category panel or options grid), `categories`, or the AutomationId
  of any Style Designer element (see `tree` in windows-ui-automation).
- `set`: values to set before the capture, in order. `label` is the field label on a
  Properties tab (with or without its colon; add `group`, the box caption, where two boxes
  share a label, such as Left in HTML's Positioning and Clipping boxes) or the option name
  on an Options tab. Values stay set for the rest of the run.

## Values

Give `value` as the screen shows it; the script reads every value back and fails the run
when it differs.

- Drop-down property: the item text (`Bold`) or the stored value (`bold`). Only the
  stored value works through UI Automation, and the screen text is ignored with no
  error, so the script presses the item by its text through MSAA.
- Size with a unit: `18pt` chooses Custom, then sets 18 and pt; a keyword such as
  `Larger` chooses it from the drop-down.
- Colour: `#RRGGBB`.
- Text, number and path fields: the text.
- Option drop-down: the text the grid shows (`Enabled`, not `true`). A stored value the
  grid doesn't know raises modal "Data Error" boxes, so only the shown texts are taken.
- Empty value on a property: back to inherited. The inheritance menu itself can't be
  opened through UI Automation or MSAA.
- Not settable: style pickers such as Bullet > Character Style. Set them in the project
  before the run.

## What it doesn't do

- Show whether a value is set on the style or inherited: the inheritance icon has no
  accessible state, and bold "overridden" option rows read the same as others.
- Scroll a long category such as HTML: editors below the fold can be set but don't
  appear in a capture.
- Open other Designer dialogs. For those, drive them step by step with the
  windows-ui-automation plugin, inside its `snapshot`/`restore` pair.

Look at every PNG before publishing it: a capture shows whatever Designer shows.

## Step by step

```powershell
Import-Module '<skill-dir>\scripts\StyleDesigner.psm1'; Import-StyleDesignerDependency
Connect-StyleDesigner -ProcessId <pid of a Designer this run started>
Open-StyleDesigner; Select-StyleType Paragraph; Select-Style 'Heading 1'
Select-StyleTab Properties; Select-PropertyCategory Font
Set-StyleProperty -Label Weight -Value Bold       # or Set-StyleOption -Option Citation -Value Enabled
Reset-StyleFocus 'Heading 1'; Save-StyleDesignerShot -Path C:\shots\h1.png -Target panel
```

Wrap them as the script does: `Save-UiState` before launching, close with No to the save
prompt, `Restore-UiState` afterwards.
