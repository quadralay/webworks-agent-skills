# Job Files (.waj)

A `.waj` names an origin (a Stationery or a project), the documents to publish, and per-target overrides. AutoMap reads it with `Automap/Core/JobReader.cs` and applies it in `AutomapCLI.cs`. Project-file structure (`<Format TargetName>`, `<FormatConfiguration>`, Merge Settings, `<Origin>`) is in the epublisher skill's `references/project-parsing-guide.md`.

## Origin Modes

`<Project path>` and `useAsStationery` pick the mode:

| `<Project path>` | `useAsStationery` | What AutoMap does |
|------------------|-------------------|-------------------|
| `.wxsp` | ignored | Stages a new project from the Stationery, adds the job's `<Files>`, applies the target overrides, builds. |
| `.wep`/`.wrp` | absent or `False` | **Builds the project in place** with its own documents. Synchronizes it with its origin first when it is out of date. The job's `<Files>`, conditions, variables, settings, `<MergeSettings>`, and `destination` are ignored. Targets are picked by `build` (or `-t`), and scripts run. A job with no `<Targets>` builds every project target. |
| `.wep`/`.wrp` | `True` (2026.1+) | Like a `.wxsp`: stages a new project from the project's design and drops its documents, groups, Merge Settings, `ProjectID`, and `<Origin>`. A `.wep` has no `.base` snapshots, so its formats resolve from the installation that runs the job (epublisher `references/file-resolver-guide.md`). |

In the Administrator's **New Job** window, **Create a new publishing job** (picker *Choose ePublisher stationery or project:*) writes the first or third mode. **Automate an existing project** (picker *Choose ePublisher project:*) writes the second.

## Output Location (Staging Folder)

The first and third modes build in a staged project, not next to the `.waj`:

```
<staging>\<JobName>\<JobName>.wrp
<staging>\<JobName>\Output\<TargetName>\      (unless the Stationery sets another output folder)
<staging>\<JobName>\Logs\<TargetName>\generate.log
```

- `<JobName>` is `<Job name>`. AutoMap **deletes `<staging>\<JobName>\` at the start of every run.** It is kept after the run unless the AutoMap preference *Remove temporary files* is on (off by default).
- `<staging>` is chosen in this order: `-s`/`--stagingdir`; the staging folder of the named workspace whose jobs folder holds the `.waj` (2026.1+); the Staging folder preference, default `%USERPROFILE%\Documents\WebWorks ePublisher AutoMap\Staging` (`AutomapPreferences.cs`). The run logs one of `Staging folder (--stagingdir): <dir>`, `Staging folder of the '<name>' workspace: <dir>`, or `Staging folder: <dir>`.
- The second mode writes into the project's own `Output\` and `Logs\` folders.
- The job log is `<JobName>-log.txt` beside the `.waj`, rewritten each run.

**Landmark IDs** (Reverb 2.0) hash each document's identity path. In the first and third modes that path is relative to the `.waj` folder (`IdentityRoot`; see epublisher `project-parsing-guide.md` § Identity paths). The IDs don't depend on the staging folder, workspace, or machine. They change when a document moves relative to the `.waj`. A document on another drive, or one that shares only the drive root with the `.waj` folder, keeps an absolute path.

## Elements

```xml
<?xml version="1.0" encoding="utf-8"?>
<Job name="help-en" version="1.0">
  <Project path="..\stationery\main.wxsp" />
  <Options skipReports="True" verboseLogging="False" />
  <PreBuild script="call prepare.bat" />
  <Files>
    <Group name="Getting Started">
      <Document path="Source\en\intro.md" />
      <Group name="Install">
        <Document path="Source\en\install.md" />
      </Group>
    </Group>
  </Files>
  <Targets>
    <Target name="WebWorks Reverb 2.0" format="WebWorks Reverb 2.0" formatType="Application"
            build="True" destination="Production Help" cleanOutput="False">
      <Conditions>
        <Condition name="PrintOnly" value="False" Passthrough="False" UseDocumentValue="False" />
      </Conditions>
      <Variables>
        <Variable name="ProductVersion" value="2026.1" UseDocumentValue="False" />
      </Variables>
      <Settings>
        <Setting name="show-first-document" value="true" />
      </Settings>
    </Target>
    <Target name="PDF - XSL-FO" format="PDF - XSL-FO" formatType="Application" build="False" />
  </Targets>
</Job>
```

| Element / attribute | Rule |
|---------------------|------|
| `<Job name>` | Required. Names the staging folder and `<name>-log.txt`. `version` is written as `1.0` and never read. |
| `<Project path>` | Relative to the `.waj` folder, or absolute. AutoMap writes it back relative. |
| `<Project useAsStationery>` | `True`/`False`, any case, default `False`. Written only when `True`. Applies only to a `.wep`/`.wrp` path. |
| `<Options skipReports verboseLogging>` (2026.1+) | Defaults `False` / `True`. `skipReports` is on only for `true`, and `verboseLogging` is off only for `false` (any case). Written only when non-default. See [Build Options](#build-options-20261). |
| `<PreBuild script>`, `<PostBuild script>` | Child of `<Job>` (runs once, before or after the targets) or of `<Target>` (runs per target). See [Scripts](#scripts). |
| `<Files>` | Holds only `<Group>` elements. Top-level group names must be unique. |
| `<Group name script>` | Holds `<Document>` and nested `<Group>` elements. `script` instead lists documents by running a script (see [Scripts](#scripts)). |
| `<Document path>` | Relative to the `.waj` folder, or absolute. AutoMap checks only that the path is valid; `validate-job.py --check-documents` checks that it exists. |
| `<Target name>` | Required. **Must match a Stationery target (`<Format TargetName>`), ignoring case.** A name the Stationery lacks stops the build (see [Errors](#errors)). `-t` matches this name, also ignoring case. |
| `<Target format>` | Must be non-empty, but AutoMap never matches it against the Stationery. Write the target's format name (`<Format Name>`). |
| `<Target formatType>` | `Application` (default), `User`, or `Project`, **case-sensitive**. |
| `<Target build>` | Default `True`, any case. Ignored when `-t` is given: then exactly the named targets build. |
| `<Target cleanOutput>` | Default `False`. Cleans the **deploy destination** before deploying, like `-l`. No effect without a deployment. |
| `<Target destination>` | Named destination; written only when set. The pre-release spelling `deployTarget` is still read (2026.1+). Resolution: [composition-jobs.md](./composition-jobs.md#destinations). |
| `<Target deployScope>` (2026.1+) | `everything`, `groups`, or `shell`, any case. Overrides the Stationery target's scope; `--deployscope` overrides both. Absent or unrecognized keeps the Stationery's scope. |
| `<DeploySettings>` (2026.1+) | Child of `<Job>`: inline destination definitions. See [composition-jobs.md](./composition-jobs.md#destinations). |

**A target with an empty `name` or `format`, or another `formatType` (`Document` included), is dropped when the job loads, with no message in the console or job log.** The reader's error goes to a log the CLI doesn't capture there. If no targets remain, a Stationery-based job reports `No job targets are selected to build...`, and a project-in-place job builds every project target. `validate-job.py` reports these targets.

### Overrides

A target overrides only what it lists. Everything else keeps the Stationery's value.

- **`<Condition name value Passthrough UseDocumentValue>`**: `value` is visibility (`True`/`False`). A condition the Stationery lacks is added.
- **`<Conditions Expression UseClassicConditions UseDocumentExpression>`**: these are the Boolean expression settings. With none present, the Stationery's settings stay (2026.1+). With any present, all three are replaced, and an omitted one takes its default: `""`, `False`, `True`. Jobs saved by an older Administrator carry all three and keep overriding the Stationery until they are removed.
- **`<Variable name value UseDocumentValue>`**: an omitted `UseDocumentValue` reads as `False`. **A variable the Stationery doesn't define is silently ignored.**
- **`<Setting name value>`**: a Target Settings override. A name the Stationery lacks is added and works only if the format defines that setting. List names and defaults with `python scripts/parse-stationery.py <stationery>`.

The Administrator (2026.1+) saves only conditions, variables, and expression settings that were changed, and adds a Stationery target to the job only when its **Build** box is selected.

### Merge Settings (multivolume TOC)

```xml
<Target name="WebWorks Reverb 2.0" format="WebWorks Reverb 2.0" formatType="Application">
  <MergeSettings title="Product Help">
    <TOC name="Guides">
      <Group name="Getting Started" title="Start Here" context="start" />
    </TOC>
    <Group name="Reference" />
  </MergeSettings>
</Target>
```

- `<Group name>` refers to a **top-level** `<Files>` group by name (case-sensitive). AutoMap writes the staged project's `<MergeGroup GroupID>` for it. A name with no matching group is skipped without a message.
- `<TOC name>` is a container and can nest.
- Without `<MergeSettings>`, every top-level group becomes a parcel, in `<Files>` order.
- The project-side form, and which formats honor containers (`merge-hierarchy`), are in epublisher `project-parsing-guide.md` § Merge Settings.

## Build Options (2026.1+)

The Administrator shows them as **Job Info > Build options**. They apply on a schedule, from **Run**, and from a bare CLI run, because a scheduled task passes no flags.

| Option | Combines with | Rule |
|--------|---------------|------|
| `skipReports="True"` (**Skip reports**) | `--skip-reports` | Either one skips reports. |
| `verboseLogging="False"` (**Verbose logging** cleared) | `-q`/`--quiet` | Either one drops the engine's progress messages from the console and job log. `generate.log` keeps full detail. |

No switch turns a stored option back on. The wrapper's injected `--skip-reports` hides what the job declares, so use `-NoDefaults` to reproduce a scheduled run exactly.

## Scripts

`script` text is written to a temporary `script.bat`, which runs with the `.waj` folder as its working directory. AutoMap replaces each `${Name}` first (`ScriptVariables.xml`):

`JobDir`, `JobFile`, `JobName`, `ProjectDir`, `ProjectFile` (the staged project), `BuildAction` (`PreBuild`/`PostBuild`), `TargetName`, `TargetOutputDir`, `TargetDeployKey`, `ErrorCount`, `DeployFolder`.

A `<Group script>` must write one document path per line to the file named by `%WWFileList%`, inside `%WWProjectDir%`. Those paths become the group's documents.

## Creating and Checking Jobs

```bash
python scripts/parse-stationery.py stationery.wxsp                 # targets (TargetName), formats, settings
python scripts/create-job.py --stationery stationery.wxsp          # interactive
python scripts/create-job.py --template --stationery stationery.wxsp > config.json
python scripts/create-job.py --config config.json --output job.waj
python scripts/validate-job.py --check-documents --check-stationery job.waj
python scripts/parse-job.py --config job.waj > config.json         # round-trip an existing job
```

`--check-stationery` checks each target name against the Stationery's targets (ignoring case) and each `formatType`. `create-job.py --config` takes:

```json
{
  "name": "help-en",
  "stationery": "..\\stationery\\main.wxsp",
  "useAsStationery": false,
  "groups": [{"name": "Getting Started", "documents": ["Source\\en\\intro.md"]}],
  "targets": [{
    "name": "WebWorks Reverb 2.0", "format": "WebWorks Reverb 2.0", "formatType": "Application",
    "build": true, "cleanOutput": false, "destination": "Production",
    "conditions": [{"name": "PrintOnly", "value": "False"}],
    "variables": [{"name": "ProductVersion", "value": "2026.1"}],
    "settings": [{"name": "show-first-document", "value": "true"}]
  }]
}
```

Set `useAsStationery` to `true` only when `stationery` names a `.wep`/`.wrp`.

## Errors

| Message (excerpt) | Cause / fix |
|-------------------|-------------|
| `Target "<name>" is not defined by the job's stationery (<path>). Resave the stationery with this target, or remove or rename the job target, then run again.` | A `<Target name>` with no same-named Stationery target. Stops the build (2026.1+). The target is rebuilt silently with format defaults (through 2025.1). A composition reports it for a member before any build, prefixed `Member '<name>': `. |
| `Unable to create project at "<staged .wrp>".` | Stationery-based job: the origin is missing or unreadable (the next line gives the reason). |
| `Unable to open project at "<path>".` | Project-in-place job: the `.wep`/`.wrp` is missing or unreadable. |
| `The target "<name>" was not found.` | A `-t` name matches no job target (case is ignored). |
| `No job targets are selected to build. Check the job's build attributes and any -t/--target names.` | Every target is `build="False"`, or `-t` matched none. |
