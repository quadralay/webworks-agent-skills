# AutoMap CLI and Administrator

Native command line of `WebWorks.Automap.exe` (`Publish/Core/PublisherAppCLI.cs`, `Automap/Core/AutomapCLI.cs`) and what the AutoMap Administrator adds. Run builds through the wrapper (SKILL.md), which forwards everything after `--` unchanged.

## Executables and Installation

| File | Location | Role |
|------|----------|------|
| `WebWorks.Automap.exe` | `<VersionRoot>\ePublisher AutoMap\` | CLI. Writes info and warnings to stdout and errors to stderr. |
| `WebWorks.Automap.Administrator.exe` | same folder | Administrator GUI (jobs, schedules, workspaces, destinations) |
| `WebWorks.AutoMap.exe` | `<Program Files>\WebWorks\ePublisher\` | Version-independent launcher that scheduled tasks run. Its description is *WebWorks ePublisher AutoMap Launcher*, but its image name matches the CLI's when case is ignored. |

`<VersionRoot>` defaults to `C:\Program Files\WebWorks\ePublisher\<version>` (`2026.1`; `Program Files (x86)` for a 32-bit install), and the installer lets the user choose another folder. Installation layout: epublisher `references/product-foundations.md`.

The installer writes registry key `HKLM\SOFTWARE\WebWorks\ePublisher AutoMap\<version>` (32-bit: under `WOW6432Node`) with `ExePath` (the **Administrator** exe), `Version` (`26.1.<build>`), and `Path`.

`scripts/Find-AutomapInstallation.ps1 [-Version <v>] [-ShowBuild] [-Verbose]` prints the CLI path and exits 0, or exits 1 when nothing is found or an argument is invalid. It reads both registry views and changes each `ExePath` to `WebWorks.Automap.exe`. It takes the highest version whose CLI exists, preferring 64-bit on a tie, and skips a key whose exe is missing. When no key leads to an existing CLI, it scans `Program Files\WebWorks\ePublisher\<n.n>*\ePublisher AutoMap\` and `Program Files (x86)\...` the same way. `-ShowBuild` adds `Build: <n>` for registry hits. The wrapper uses `-ExePath`, then `AUTOMAP_EXE_PATH`, then this script.

## Input Files

| Argument | What the CLI does |
|----------|-------------------|
| `.wep`, `.wrp`, `.wrtp` | Builds every target, or only the `-t` targets |
| `.waj` | Job: builds its `build="True"` targets, or only the `-t` targets ([job-file-guide.md](./job-file-guide.md)) |
| `.wacj` | Composition job ([composition-jobs.md](./composition-jobs.md)). Chosen by extension. |
| `.wxsp`, or any other file | **Builds nothing.** Prints `[ERROR] AutoMap cannot build "<file>". It builds project files (.wep, .wrp) and job files (.waj, .wacj).` (translated) and exits 1 (2027.1+). Prints nothing and exits 0 (through 2026.1). For a Stationery, build a `.waj` that names it. The wrapper refuses a `.wxsp` (exit 2). |

Exactly one file argument. Anything else builds nothing, and the CLI says so on stderr:

- None: `No job or project file specified`. Exits 1 (2027.1+), or **0** (through 2026.1).
- More than one: `More than one job or project file specified: "<a>", "<b>". Specify one file, and put quotation marks around a path that contains spaces.` (translated), exit 1 (2027.1+). The same message as for none, exit **0** (through 2026.1).

The wrapper refuses a second file with an extension from the table before launch, and exits 2 when AutoMap prints `No job or project file specified`.

## Option Syntax

- Short options: `-t A`, bundled switches `-cn`. A short option can't take `=` (`-s=dir` fails).
- Long options: `--target=A,B` or `--target A,B`. Long names are case-sensitive.
- `-t` repeats (`-t A -t B`) or takes a comma list. List items aren't trimmed: `"A, B"` looks for a target named ` B`.
- A bare `--` makes every later argument a file argument.
- `--help` or `-?` prints the option list; `--usage` prints a short form. There is no `-h`.
- `--version` or `-v` (anywhere on the line, any case) prints `Major.Minor.Build`, for example `2025.1.4652`, and exits 0 (2025.1+).
- **An unknown option stops parsing.** A long option, or a short one on its own such as `-z`, prints `error:  unknown option specified (<opt>)` with usage. An unknown letter in a bundle such as `-cx` prints `error:  unknown option '<c>' specified.` without usage. An option that takes a value must be last in its bundle: `-tc` prints `error:  invalid option combination 'tc'` without usage, and stops parsing too. These messages are always English, and the wrapper exits 2 on each.
  - Nothing is built, wherever the option is, and the exit code is 1 (2027.1+).
  - Arguments after it are ignored and the exit code doesn't show it (through 2026.1). A file **before** it is built and deployed, without the options after it, even `--nodeploy`. A file after it isn't read, so the run ends with `No job or project file specified` and exits 0.
- An option missing its value prints `error:  option --<name> requires parameter '<p>'.  Exiting.` and exits -1. An empty `--target=` behaves the same way.

## Native Options

| Option | Effect |
|--------|--------|
| `-t`, `--target=<a>,<b>` | Build only these targets. Matched to `TargetName` (projects) or `<Target name>` (jobs), **ignoring case**. On a job it replaces the `build` flags. An unmatched name logs `The target "<name>" was not found.` |
| `-c`, `--clean` | Clean build |
| `-n`, `--nodeploy` | Don't deploy |
| `-d`, `--deployfolder <dir>` | Deploy every target to this folder (relative to the current directory). Overrides named destinations and `--destination`. |
| `-l`, `--cleandeploy` | Clean the deploy location first. Within the target's deploy scope. |
| `-u`, `--update` | Rescan conditions, styles, variables, and cross-references, then save the project before building |
| `-j`, `--justupdate` | Update and save only; no generation |
| `-s`, `--stagingdir <dir>` | Staging folder for Stationery-based jobs ([job-file-guide.md](./job-file-guide.md#output-location-staging-folder)) |
| `-f`, `--nonotify` | Send no job-result e-mail (Administrator e-mail preferences) |
| `--skip-reports` | Skip report pipelines (2025.1+). Combined with a job's `skipReports` by OR. |
| `-q`, `--quiet` | Drop the engine's info progress from the console and job log; warnings, errors, and CLI milestones stay. `generate.log` keeps full detail. A quiet run logs `Suppressing build progress messages ...` once. Combined with a job's `verboseLogging="False"`: either one quiets the run. (2026.1+) |
| `--deployscope=<everything\|groups\|shell>` | Override every target's deploy scope (any case; an unknown value is ignored). No effect on a `.wacj`. (2026.1+) |
| `--destination=<name>` | Deploy every built target to this named destination. Logs `Destination override (--destination): deploying target "<t>" to "<name>".` when the name differs. (2026.1+) |
| `--deploysettings=<file>` | Inline destination definitions file (`deploy.prefs` entry schema; `file`, `s3`, and `platform` (2027.1+) only). A load failure exits 1 before any build. (2026.1+) |
| `--dryrun` | Make every deployment in the run dry: Amazon S3 and WebWorks Platform (2027.1+) destinations report what they would deploy and change nothing; other destinations skip deployment. No switch forces a dry destination live. (2026.1+) |

Destination resolution, deploy scope, S3, WebWorks Platform (`WEBWORKS_PLATFORM_TOKEN`), and dry-run behavior: [composition-jobs.md](./composition-jobs.md). How each option behaves on a `.wacj`: [composition-jobs.md](./composition-jobs.md#cli-options-on-a-wacj).

## Workspace Commands (2026.1.4785+)

```text
--addworkspace=<name> --workspacejobs=<dir> --workspacestaging=<dir> [--replaceworkspace]
--removeworkspace=<name>
--listworkspaces
```

- Each runs alone: no project or job file, one command per run, no version banner, no license refresh (works on an unlicensed machine). Through the wrapper: `Invoke-Automap.ps1 -- --listworkspaces`.
- `--addworkspace` applies the Administrator's checks. The name can't be `Default` or an existing name (ignoring case). The jobs folder can't equal, contain, or sit inside another workspace's jobs folder, Default included. The staging folder can't be another workspace's. Missing folders are created, and paths are stored as full paths. Re-adding the same name with the same folders changes nothing (exit 0). The same name with other folders is refused (`A workspace named '<name>' already exists.`) unless `--replaceworkspace` is given.
- `--removeworkspace` takes the workspace off the list and leaves its folders, jobs, and tasks. An unknown name exits 0.
- `--listworkspaces` prints `name<TAB>jobs folder<TAB>staging folder`, one line per named workspace, and nothing else. Default isn't listed.
- Exit 0 on success or no change, 1 when refused. Errors without a change: a file argument (`The workspace options run on their own, without a job or project file: <args>`), two commands at once, or `--workspacejobs`/`--workspacestaging`/`--replaceworkspace` without `--addworkspace`.
- The list is `Workspaces.prefs` in `%ProgramData%\WebWorks\ePublisher AutoMap\<version>\`, machine-wide. A change locks `Workspaces.prefs.lock` and gives up after 10 seconds (`Another program is changing the workspace list "<path>". Try again in a moment.`). Don't edit it by hand. Workspace destinations live in `automap-workspace.xml` in the jobs folder ([composition-jobs.md](./composition-jobs.md#destinations)).

## Format Pack Commands (2027.1+)

```text
--installformatpack=<pack version or zip file>
--removeformatpack=<pack version>
```

- `--installformatpack` installs a format pack, so that projects can build with it. A value with the form of a pack version (`--installformatpack=2026.1.4788`) is a published pack, which AutoMap downloads from WebWorks; any other value is the pack's zip file. Give a zip file that is named like a pack version with its folder (`.\2026.1.4788`). What a pack is and how a project's `FormatVersion` selects one: the epublisher skill's `references/file-resolver-guide.md` § Format Version.
- Each runs alone, with no version banner and no license refresh. A job or project file or a workspace option with it is refused (`--installformatpack and --removeformatpack run on their own, without a job or project file and without a workspace option.`), and so are both in one command (`Give one of --installformatpack and --removeformatpack at a time.`). Run `WebWorks.Automap.exe` directly: `Invoke-Automap.ps1` stops without a project or job file.
- Needs administrator rights (`Installing a format pack needs administrator rights. Run this command as an administrator.`). Only administrators can change `%ProgramData%\WebWorks\ePublisher\Format Packs`, and ePublisher doesn't use the packs in that folder if other users can change it. Never create or fill the folder by hand.
- Installs only a pack WebWorks signed. Windows verifies the signature before anything is installed, with no network connection: the catalog `manifest.cat` in the zip file has to hold the pack's manifest, and its signer has to be WebWorks. Refused, exit 1: `The format pack <file> was not installed: it is not signed. ePublisher installs a format pack for all users only when WebWorks signed it.`, `The format pack <file> was not installed: Windows cannot verify its signature. <reason>` (also a pack changed after it was signed), and `The format pack <file> was not installed: it is signed by <signer>, not by WebWorks.` Never edit or repack a pack's zip file.
- By version: AutoMap reads the list of published packs at `https://packs.webworks.com/released/index.json`, logs `Downloading format pack <version> (<size> MB)`, and installs the download after the same signature and file checks as a zip file. A pack that needs a base that isn't installed gets the base first, the same way. A pack that is installed is left alone and nothing is downloaded, not even the list, so a setup script can be rerun offline. The administrator check comes before any download. Refused, exit 1: `The list of published format packs cannot be downloaded from <address>: <reason>` (no connection, a proxy, or a firewall that blocks `packs.webworks.com`), `The list of published format packs at <address> cannot be read: it is damaged, or was written for a later version of ePublisher.`, `Format pack <version> is not in the list of published format packs at <address>.` (a pack that was never released, or a mistyped build), `Format pack <version> cannot be downloaded from <address>: <reason>`, `Format pack <version> was not installed: its download from <address> has <n> bytes, and the list of published format packs gives <n> bytes.`, and `The format pack <file> was not installed: it is format pack <version>, not format pack <version>.` On a computer that can't reach WebWorks, download the zip file elsewhere and install it by file.
- From a zip file, a pack that holds only the files that differ from its base needs the base installed first (`Format pack <version> holds only the files that differ from its base, format pack <base>, which is not installed on this computer. Install format pack <base> first.`).
- Every file is checked against the pack's manifest (size and SHA-256) before the pack's folder is put in place. A failed install leaves nothing behind.
- Prints `Installed format pack <version>: <folder>`, or `Format pack <version> is already installed; nothing changed.` An installed pack that no longer matches the pack file is replaced. Exit 0 on success or no change, 1 on an error.
- `--removeformatpack` removes an installed pack by its version, such as `--removeformatpack=2026.1.4788`: any pack, internal or released, a base included. It needs administrator rights (`Removing a format pack needs administrator rights. Run this command as an administrator.`). A value that is not a pack version is refused (`<value> is not the version of a format pack. A format pack is named by its build, such as 2026.1.4788.`). Never delete a pack's folder by hand.
- After a removal, a project pinned to the pack no longer generates (the not-installed error), and a project that follows its Base Format Version builds with the newest pack that remains. Every installed pack is a complete folder, so removing a base leaves the packs installed against it working; installing another pack against that base needs the base again.
- Prints `Removed format pack <version>.`, or `Format pack <version> is not installed; nothing changed.` Both exit 0, so a cleanup script can be rerun. A pack with a file in use stays installed (`Format pack <version> was not removed: <reason>`, exit 1). `Format pack <version> is removed, but some of its files were not deleted: ...` (exit 1) means the pack is no longer used and the same command deletes the rest.

## Exit Codes (native)

| Code | Meaning |
|------|---------|
| 0 | No error counted. See the caveats below. |
| 1 | Error: build or deploy error, unreadable job, `Another AutoMap process is already processing this job.`, workspace command refused. Also a command line AutoMap can't use: an unknown option or invalid bundle, no file or more than one, or a file it doesn't build (2027.1+) |
| 2 | Aborted (Ctrl+C or console closed) |
| -1 | Option missing its value |

**An error in any target exits 1 (2027.1+).** The exit code of a `.wep`/`.waj` run counts the errors of the whole run, so `-t Good,Missing` exits 1 too. Each target is still deployed or skipped on its own errors, and the `ErrorCount` script variable still restarts at each target. A target without a deploy destination is an error unless the run uses `-n`, so check for one first when a build that exited 0 (through 2026.1) starts to exit 1.

**The error count restarts at each target (through 2026.1).** A `.wep`/`.waj` run's exit code reflects only errors logged after the **last** target started. A multi-target run whose earlier target failed can exit 0. So can `-t Good,Missing`, because the not-found error is logged before the first target starts. Errors that stop a run before any target builds (a job target missing from the Stationery, an unreadable origin) and composition errors still exit 1. Read `generate.log` and the job log, or use the wrapper's log scan, rather than trusting exit 0 from a multi-target run.

**A command line AutoMap can't use exits 0 (through 2026.1).** See [Input Files](#input-files) and [Option Syntax](#option-syntax).

The wrapper's own codes and how it maps native codes are in SKILL.md.

## Logs

- Per target: `<project folder>\Logs\<TargetName>\generate.log`. For Stationery-based jobs, the project folder is `<staging>\<JobName>\`.
- Per job: `<JobName>-log.txt` beside the `.waj`/`.wacj`. It starts with `Running <product> version <v>.` and `Publishing job '<name>' started at ...`, and ends with `<w> warning(s), <e> error(s) reported.`
- Markers come from `Publish/Core/Resources/Messages*.resx` and are the same in every log: `[WARN]`/`[ERROR]`/`[FATAL]` in English; `[WARNUNG]`/`[FEHLER]`/`[UNBEHEBBAR]` in German; `[AVERTISSEMENT]`/`[ERREUR]`/`[IRRÉCUPPÉRABLE]` in French (that spelling ships); `[警告]`/`[エラー]`/`[致命的]` in Japanese. Info lines have no marker.

## Administrator-Only Features

- **New Job** offers *Create a new publishing job*, *Automate an existing project*, and *Compose published parcels into a website (Composition Job)*. See [job-file-guide.md](./job-file-guide.md#origin-modes) and [composition-jobs.md](./composition-jobs.md#administrator).
- **Job Info > Build options**: Skip reports and Verbose logging, stored in `<Options>`.
- **File > Workspace** switches workspaces; **Manage Workspaces...** edits them. The CLI commands change the same list, and the Administrator re-reads it when either opens.
- **Edit > Deploy Destinations...** (also on the toolbar, beside a target's **Deploy to** list, and in the composition editor) opens one dialog with two tabs:
  - **Workspace**: `automap-workspace.xml`, Folder, Amazon S3, and WebWorks Platform (2027.1+) only, no credentials. Every job in the workspace can use these destinations, on any machine.
  - **Local**: `deploy.prefs` in `%LOCALAPPDATA%\WebWorks\ePublisher Platform\<version>\`, one per Windows user, shared with Designer and Express. A task running under another account doesn't see it. **Copy to Workspace** copies a Folder, S3, or WebWorks Platform (2027.1+) entry to the Workspace tab.
  - The Administrator no longer writes destinations into job files. A job's existing `<DeploySettings>` entries are shown on the **Job Deploy Destinations** page with **Move to Workspace**.
  - A WebWorks Platform destination's **Deployment Type** names its organization: `WebWorks Platform: <organization>`, then `, <host>` when its address isn't `https://platform.webworks.com`, then `, not connected` when `WEBWORKS_PLATFORM_TOKEN` is unset and this Windows user has no saved connection to that address and organization. A target's **Deploy to** list shows `<name> (<that text>)`, with `, local` or `, this job` before the closing parenthesis for a local or job destination. (2027.1+)
- **Job > Preview Output in Browser** (beside **Explore Output**) lists one entry per deploying target. A target that isn't generated shows *(not generated)*.
  - **Folder**: opens the entry page as a `file://` URL (`index.html` unless the shell record names another).
  - **S3**: tries, in order, the CloudFront distribution domain (one `GetDistribution` call), the S3 website endpoint, then the REST address of the entry object. The last two are checked with a HEAD request first. On failure it reports why each attempt failed. Nothing is saved, and no presigned URL is used.
  - **Groups**-scope targets: S3 reports the scope. Folder opens the job's group entry page when a shell is deployed there.
- **Preferences > General > Reset Evaluation Materials** restores the **Quantum Sync Trial** workspace (`C:\Users\Public\Documents\WebWorks ePublisher AutoMap\Quantum Sync Trial\`, jobs `Quantum Sync Help`, `Quantum Sync Release Notes`, `Quantum Sync Site Shell`). An interactive install seeds it. These aren't the user's jobs.

## Scheduling

- **Job > Schedule Job** creates the Task Scheduler task `waj <job name>`. Its action runs the launcher, so the task survives upgrades. A task runs the CLI with no flags, so build behavior belongs in the job's `<Options>`.
- A task that deploys to a WebWorks Platform destination and doesn't run as the Windows user who connected sets `WEBWORKS_PLATFORM_TOKEN` in its environment. It may hold several tokens separated by `;`; each deploy uses the token of its destination's organization, else that user's saved connection to it, and fails naming the tokens' organizations when there is neither. (2027.1+) See [composition-jobs.md](./composition-jobs.md#webworks-platform-20271).
- **Last Run Result** is the CLI's exit code: `0x0`, `0x1` (errors; read the job log), `0x2` (aborted), and `0x41301` while running. A console stuck in text-selection mode can lose the code and block later runs under the single-instance policy (through 2025.1). The fix is to press Esc or end the task.
- Tasks are named by job name, so same-named jobs in different workspaces share one task. **Run** repoints the task to the job being run: silently when the task has no triggers, after a warning when it does. The jobs list shows `The scheduled task 'waj <job name>' runs another job file: <path>`.
- With x86 and x64 installs side by side, a task keeps the launcher path of the install that created it. The **Schedule...** dialog edits the task's actions. The job log's `Running ... version` line shows which install ran.
- To schedule a project that has no job, schedule a script that calls the wrapper and exits with its exit code.
