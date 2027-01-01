---
name: automap
description: >
  AUTHORITATIVE REFERENCE for WebWorks AutoMap, the ePublisher build CLI
  (WebWorks.Automap.exe). Use when running or scripting an ePublisher build
  (CI/CD, scheduled tasks), finding the AutoMap installation, reading build
  results and generate.log counts, creating or editing .waj job files
  (Stationery or project origin, per-target overrides, staging folder), or
  (2026.1+) running .wacj composition jobs, deploy scope, inline or workspace
  destinations, Amazon S3 / CloudFront deploys, --dryrun, and AutoMap
  workspace commands, or (2027.1+) WebWorks Platform deploys and
  WEBWORKS_PLATFORM_TOKEN.
---

# automap

AutoMap is proprietary. Use this skill and the ePublisher source facts it cites, not general knowledge. Project-file structure (`.wep`/`.wrp`/`.wxsp`) belongs to the **epublisher** skill.

## Version in Use

Unmarked content is true for every ePublisher version from 2024.1 on. Before you answer from content with a version marker, such as `(2026.1+)`, `(2026.1.4788+)`, or `(through 2025.1)`, find the version in use and apply the marker as the epublisher skill's `references/version-compatibility.md` says.

## Run Builds Through the Wrapper

```bash
powershell -ExecutionPolicy Bypass -File "<skill-dir>/scripts/Invoke-Automap.ps1" [wrapper options] -- <AutoMap options> <file>
```

Use the wrapper's full path from this skill's base directory, and don't `cd` first. File paths may be absolute or relative to the current directory. Everything after `--` goes to `WebWorks.Automap.exe` unchanged. Native options: `references/cli-reference.md`.

| Wrapper option (before `--`) | Effect |
|------------------------------|--------|
| `-NoDefaults` | Native behavior: no injected flags, no target requirement. Use for production runs, and for installs without `--skip-reports` (through 2024.1). |
| `-AllTargets` | Waive only the target requirement (a `.waj` builds its `build="True"` targets; a project builds all of them) |
| `-ExePath <path>` | AutoMap executable. Order: `-ExePath`, `AUTOMAP_EXE_PATH`, then `scripts/Find-AutomapInstallation.ps1`. A set override that doesn't exist exits 3. |
| `-Help` (`-h`, `--help`, `-?`) | Usage |

Unless `-NoDefaults` is given, the wrapper:

- adds `-n` unless the arguments have `-n`/`--nodeploy` or a deploy option (`-d`, `--deployfolder`, `-l`, `--cleandeploy`, `--deploysettings`, `--deployscope`, `--destination`, `--dryrun`);
- adds `--skip-reports` (2025.1+) unless it is already there;
- requires `-t`/`--target`, or `-AllTargets`. Without one it exits 2 and lists the file's targets.

It prints the added flags on an `[INFO]` line. A `.wacj` always runs with native semantics. Workspace commands (`--addworkspace`, `--removeworkspace`, `--listworkspaces`) take no file, and the wrapper prints their output. `-c` (clean) is never added.

```bash
W="<skill-dir>/scripts/Invoke-Automap.ps1"
powershell -ExecutionPolicy Bypass -File "$W" -- -t "WebWorks Reverb 2.0" project.wep            # dev build: no deploy, no reports
powershell -ExecutionPolicy Bypass -File "$W" -- --target="WebWorks Reverb 2.0,PDF - XSL-FO" project.wep        # several targets
powershell -ExecutionPolicy Bypass -File "$W" -AllTargets -- job.waj                             # the job's build="True" set
powershell -ExecutionPolicy Bypass -File "$W" -NoDefaults -- -c -l -t "WebWorks Reverb 2.0" project.wep  # production: deploy + reports
powershell -ExecutionPolicy Bypass -File "$W" -- --dryrun composition.wacj                        # rehearse a compose
```

When another skill or command invokes this one, run the build, report the table below, and return without offering anything else:

```
**Build [successful|failed].**

| Item | Value |
|------|-------|
| Project/job file | `path` |
| Target(s) | ... |
| Output location | `full/path` |
| Build time | N seconds |
| Exit code | N |
| Log warnings/errors | N warning(s), N error(s) |
```

## Results

| Wrapper exit | Meaning |
|--------------|---------|
| 0 | AutoMap exited 0 (but see the caveat below) |
| 1 | AutoMap exited non-zero (error 1, aborted 2, missing option value -1; the native code is in `[ERROR] Build failed with exit code <n>`), the exe couldn't start, or a workspace command was refused |
| 2 | Argument error, from the wrapper (no file argument, more than one, a `.wxsp`, no target, `-ExePath` without a value) or from AutoMap (an unknown option, an invalid bundle such as `-tc`, or `No job or project file specified`). AutoMap itself exits 1 for these and builds nothing (2027.1+). It exits 0, and still builds when the bad option comes after the file (through 2026.1). |
| 3 | AutoMap not found |
| 4 | File argument doesn't exist |

The wrapper discards AutoMap's stdout and passes stderr through (AutoMap's `[ERROR]` lines), and fails the run with exit 2 when AutoMap reports an unknown option, an invalid bundle, or no file. After exit 0 it scans every `generate.log` written during the run and prints `[INFO]`, `[WARNING]`, or `[ERROR] <w> warning(s), <e> error(s) in Logs/<target>/generate.log`; a `.wacj` gets `<name>-log.txt` instead. Logs older than the run (less a 60-second margin) are skipped. The scan matches the localized markers (`references/cli-reference.md` § Logs). It never changes the exit code.

**Exit 0 doesn't prove success (through 2026.1).** The native exit code counts only errors after the last target started, so a failed earlier target can exit 0. An error in any target exits 1 (2027.1+).

After exit 0, check the scan lines. After exit 1 there is no scan, and the failed target can be any of them. On any count, and after exit 1, read the `generate.log` of each target in the run:

```bash
grep -nE '\[ERROR\]|\[WARN\]' "<project-or-staging>/Logs/<target>/generate.log"
```

Deploy errors and `The target "<name>" was not found.` aren't in `generate.log`. Read them in the `[ERROR]` lines the wrapper passes through, or in the job log.

Where things land:

- `.wep`/`.wrp`: `<project folder>\Output\<target>\` and `Logs\<target>\generate.log`.
- `.waj` with a Stationery, or a project with `useAsStationery="True"`: `<staging>\<JobName>\Output\<target>\` and `Logs\...`. The default `<staging>` is `%USERPROFILE%\Documents\WebWorks ePublisher AutoMap\Staging`. The run's `Staging folder...` line names the folder actually used (`[INFO] Logs under staging folder: <dir>`). See `references/job-file-guide.md` § Output Location.
- Job log: `<JobName>-log.txt` beside the `.waj`/`.wacj`.

## Job Files

Python 3.10+ (`pip install -r scripts/requirements.txt`; on Windows `py -3 scripts/<tool>.py`). Don't use the Python in an ePublisher installation's `Helpers\` folder: it has no pip and none of these requirements. Each tool accepts `.waj` and `.wacj`.

| Script | Use |
|--------|-----|
| `parse-stationery.py <wxsp>` | Targets (`TargetName`), formats, Target Settings names and defaults |
| `create-job.py --stationery <s>` / `--template --stationery <s>` / `--config <json> --output <file>` / `--template --composition` | New `.waj` or `.wacj` |
| `parse-job.py [--json\|--config] <job>` | Show a job, or export it as a `create-job.py` config |
| `validate-job.py [--check-documents] [--check-stationery] [--check-members] <job>` | Preflight. `--check-stationery` checks target names against the Stationery. `--check-members` is for compositions. Exit 0 pass, 1 file error, 2 bad args, 3 failed. |
| `list-job-targets.py [--enabled\|--disabled] [--simple] <job>` | Targets and their `build` flags; members and selected targets for a `.wacj` |

Key rules (details in `references/job-file-guide.md`):

- `<Target name>` must match a Stationery `TargetName`, ignoring case; a missing one stops the build. `format` isn't matched. `formatType` must be `Application`, `User`, or `Project`.
- A `.wep`/`.wrp` origin without `useAsStationery="True"` builds the project in place and ignores the job's documents and overrides.
- `-t` on a job builds exactly the named targets, ignoring `build`.

## References

| Read | When |
|------|------|
| `references/cli-reference.md` | Native options and syntax, input files, native exit codes, logs and markers, installation and registry, workspace commands, the format pack commands, Administrator-only features, scheduling |
| `references/job-file-guide.md` | `.waj` elements and attributes, origin modes, staging folder, overrides, Merge Settings, build options, scripts, job errors |
| `references/composition-jobs.md` | `.wacj` grammar, federated vs. derivative members, output target selection, deploy scope, destination resolution, S3/CloudFront, WebWorks Platform and `WEBWORKS_PLATFORM_TOKEN`, `--dryrun`, deploy and compose errors |

Related skills: **epublisher** (project files, target names, version gates in `references/version-compatibility.md`), **markdown-integration** (Markdown++ sources), **reverb2** (Reverb output, composed-site layout), **pdf-xslfo** (PDF - XSL-FO build failures).

## Troubleshooting

| Symptom | Check |
|---------|-------|
| Exit 3, `AutoMap installation not found` | `Find-AutomapInstallation.ps1 -Verbose`; registry `HKLM\SOFTWARE\WebWorks\ePublisher AutoMap\<version>` (or `WOW6432Node`). Or pass `-ExePath`. |
| `error:  unknown option specified (...)`, `error:  unknown option '<c>' specified.`, or `error:  invalid option combination '<letters>'` on stderr | Not a native option (old wrapper flags `--deploy`, `--no-clean`, `--with-reports`, `--all-targets`, `--verbose` don't exist), or the install predates it (`--skip-reports` is 2025.1+, so use `-NoDefaults`). An invalid combination has an option that takes a value before the end of a bundle: write `-ct <name>`, not `-tc`. The wrapper exits 2. Nothing was built (2027.1+). AutoMap ignored everything after the option, even `-n`, so a file before it was built and may have been deployed (through 2026.1). |
| `The target "<name>" was not found.` | List names with `parse-stationery.py`, or epublisher `scripts/parse-targets.py`. Comma lists aren't trimmed. |
| `Target "<name>" is not defined by the job's stationery ...` | Resave the Stationery with that target, or rename or remove the job target |
| No output next to the `.waj` | It's in the staging folder (see Results) |
| `Another AutoMap process is already processing this job.` | The same job is running (scheduled task?) |
| `Deploy destination "<name>" is not defined in deploy.prefs, the job file or its workspace. ...` or `Output target "<t>" has no deploy destination. ...` (2027.1+); `Cannot find the deploy setting "<name>" in preferences.` (through 2026.1) | Define the destination where this run can see it, or set the target's destination. `references/composition-jobs.md` § Destinations. |
| `Not connected to WebWorks Platform. Use Connect, or set WEBWORKS_PLATFORM_TOKEN.` (2027.1+) | No token for this Windows user. A scheduled task, service, or CI run sets `WEBWORKS_PLATFORM_TOKEN` in its environment. `references/composition-jobs.md` § WebWorks Platform. |
| `Another process is holding '<file>' open: <reason> Attempt <n> of <m> failed; retrying.` (warning) | Another process (often a virus scanner or indexer) held a file ePublisher was writing. Harmless unless the retries run out. |
| `Unable to replace '<file>' after <n> attempts because another process kept it open. ...` | Exclude that folder from real-time virus scanning, search indexing, or backup. |
| `The ePublisher conversion macros did not run in Microsoft Word.` (warning) | Security policy blocked `wwdoc.dotm`, for example the Defender attack surface reduction rule "Block Win32 API calls from Office macros". IT checks Defender block events for `wwdoc.dotm` (ePublisher Silent Installation Guide, attack surface reduction section). |
| `Document '<doc>' could not be converted. The output for this document is missing.` (error) | Usually the macro warning above. The build fails and doesn't deploy. |
| `The "WebWorks Rasterizer" printer is not available, ...` (warning) | Start the Print Spooler service, then run `Rasterizer_Helper.exe` from the AutoMap program folder as administrator |
| `The default printer in Windows is now "<printer>", because it could not be set back to "<printer>". ...` (warning) (2027.1+) | Printing from Word or FrameMaker changed the Windows default printer, and ePublisher couldn't set it back, for example because the printer was removed during the build. The output isn't affected. Choose the default printer in the Windows settings. |
| `Image '<image>' could not be exported from the document '<document>', so it is missing from the output or out of date. ...` (error) (2027.1+) | The end of the message gives the reason. If Word stopped or a dialog blocked it, ePublisher has already tried twice: resolve the dialog if there is one, then generate again. If the `WebWorks Rasterizer` printer isn't available, install it as described above. The next build exports the image again without a clean. AutoMap returns 1 and doesn't deploy that output target. The other output targets are still built and deployed. |
| `Attempt to render PostScript to '<image>' failed.` or `Attempt to render PostScript to '<image>' returned '<reason>'.` (error) (2027.1+) | Ghostscript couldn't render the image, and ePublisher has already tried twice. If the reason says `Unable to load DLL`, install Ghostscript: a silent ePublisher installation never installs it. Otherwise the reason usually points to a fault in the image, such as a PostScript error in an EPS file, or to a program that has the output file open. The next build renders the image again without a clean. AutoMap returns 1 and doesn't deploy that output target. The other output targets are still built and deployed. Through 2026.1 this was a warning, and the exit code stayed 0. |
| `Acrobat Distiller showed the dialog "<dialog>" while ePublisher was creating a PDF, and then did nothing for 60 seconds. ...` or `Acrobat Distiller did nothing for 300 seconds while ePublisher was creating a PDF. ...` (warning) (2027.1+) | Nobody answered Distiller's dialog, or Distiller hung. ePublisher closed it and made that PDF and the output target's remaining PDFs without it. Warnings that a PDF could not be created with Distiller or Save As PDF come with it. This alone leaves the exit code at 0, so check that the PDFs are there. The dialog `Confirm Security` asks whether the file is from a trustworthy source. To stop it, the user can turn on **Trust all files opened via Acrobat Distiller** in Distiller's Security preferences, for the Windows account that runs the build. It applies to every file Distiller opens, so leave that decision to the user. Without this warning, a PDF build that seems to hang may be waiting for that dialog (through 2026.1). |
| `Your contract doesn't include <product> <version>. ...` (stderr at startup) | The license doesn't cover this version. Renew; reinstalling doesn't help. |
