# Composition Jobs (.wacj), Deploy Scope, and Destinations

> **Applies to ePublisher 2026.1 and later.**

Two parts arrived in a later build (2026.1.4785+): workspaces (`automap-workspace.xml`, the workspace commands) and the forwarding of run-wide switches to member builds.

A composition job combines WebWorks Reverb 2.0 output that is already deployed into one site under a shared shell. Each parcel project deploys its content groups and the shell project deploys the site files, all to one shared destination. The `.wacj` then reads the deployed records, splices the combined TOC into the shell, refreshes `sitemap.xml`/`url_maps.xml`, and rotates the cache key, without rebuilding content. The on-disk result and how to verify it are in the reverb2 skill's `references/federation-architecture.md`. Only Reverb 2.0 declares the composition capability (`format.wwfmt`).

`WebWorks.Automap.exe` runs a file as a composition when its extension is `.wacj` (`AutomapCLI.IsCompositionJobFile`). A `.wacj` without a `<CompositionJob>` root fails to load.

## Grammar

```xml
<?xml version="1.0" encoding="utf-8"?>
<CompositionJob name="product-docs" version="1.0">
  <Jobs target="Web Help">
    <Job path="shell\shell.waj"     role="shell"/>
    <Job path="install\install.waj" role="parcel" build="true"/>
    <Job path="admin\admin.wep"     role="parcel" target="Online Docs"/>
  </Jobs>
  <MergeSettings>
    <TOC name="Guides">
      <Group name="Installation Guide"/>
    </TOC>
    <Group name="Administration Guide"/>
  </MergeSettings>
  <Destination name="ProductionMirror"/>
</CompositionJob>
```

| Element / attribute | Rule |
|---------------------|------|
| `<Jobs target>` | Output target name for every member. Optional; see [Output target selection](#output-target-selection). |
| `<Job path>` | A `.waj`, `.wep`, or `.wrp`, relative to the `.wacj` folder. |
| `<Job role>` | `shell`, `parcel`, or `infer` (default; also used for any unrecognized value). Any case. |
| `<Job build>` | Default `false`. See [Federated and derivative members](#federated-and-derivative-members). |
| `<Job target>` | Overrides `<Jobs target>` for this member. |
| `<MergeSettings>` | Omitted: **Automatic**, every parcel found at the destination. With `<Group name>`/`<TOC name>` placements: **Custom**. `discover="true"` plus placements: Custom with **Also include newly published parcels not listed above**. `<Group name>` is a deployed group name. GroupIDs change between builds, so never use them. A listed group with no deployed output is warned about and left out. `<MergeSettings title>` is unused and warned about (the site title comes from the shell build). |
| `<Destination name>` | The shared destination; see [Destinations](#destinations). The pre-release spelling `<DeployTarget>` is still read and saved back as `<Destination>`. |

The log is `<name>-log.txt` beside the `.wacj`. The exit status is 0 on success and 1 on any error. A missing shell record, a failed target selection, an undefined destination, and a failed member build are all errors.

## Federated and Derivative Members

| `build` | Who builds and deploys the member | Where its output lands |
|---------|-----------------------------------|------------------------|
| absent / `false` (**federated**) | The member's own job, on its own schedule | Wherever that job deploys. It must be this composition's destination. |
| `true` (**derivative**) | The composition, in a separate `WebWorks.Automap.exe` process, before composing | This composition's destination |

A derivative member's process gets:

| Argument | Value |
|----------|-------|
| `--target=` | The member's selected output target |
| `--destination=` | The composition's `<Destination name>` |
| `--deployscope=` | `shell` for `role="shell"`, `groups` for `role="parcel"`; none for `infer` (the member's own scope applies) |
| `--deploysettings=` | A temporary file merging the `--deploysettings` overlay, the workspace destinations, and the composition's inline definitions. If the member job's own `<DeploySettings>` defines the same name, the member's definition wins. |
| `--dryrun` | When the composition run is dry |
| `--clean`, `--update`, `--skip-reports`, `--quiet`, `--nonotify`, `--stagingdir=` | Each one given to the composition run as `-c`, `-u`, `--skip-reports`, `-q`, `-f`, or `-s` |

Log lines: `Member builds receive these command-line options from this run: <list>` (only when there are some), `Member builds receive destination definitions from <source>: <names>.`, and `Building member job: <path> (deploys to this composition's destination '<name>').` A failing member stops the run with `Member build failed (exit <n>): <path>`.

The composition checks federated members up front and warns without failing:

```text
Member 'admin': its job deploys output target 'Web Help' to destination 'TeamMirror', not to this composition's destination 'ProductionMirror'. Output deployed by that job will not appear at this composition's destination.
Member 'admin': its job declares no destination for output target 'Web Help', so its output does not deploy anywhere this composition can read. Deploy that target to destination 'ProductionMirror', or check Build for this member in the composition.
```

Hand-written members default to federated (`build` absent). Members added in the Administrator's composition editor have **Build** checked.

## CLI Options on a .wacj

| Option | Effect |
|--------|--------|
| `--dryrun` | Applies, and is forwarded (see [Dry run](#dry-run)). |
| `--deploysettings` | Applies to `<Destination>` resolution, and is forwarded. |
| `-c`, `-u`, `--skip-reports`, `-q`, `-s`/`--stagingdir` | Forwarded to `build="true"` members only. `-s` matters only to a member that stages (a Stationery-based job). |
| `-f`/`--nonotify` | No notification for the composition, and forwarded. |
| `-t`, `--deployscope`, `--destination` | Ignored. Members get their selected target, the scope from their role, and the composition's destination. |
| `-n`, `-j`, `-d`, `-l` | Ignored, not forwarded. A member job's own `cleanOutput` still applies. |

Ignored options produce no log line. The wrapper passes a `.wacj` run through unchanged: nothing injected, no target required.

## Output Target Selection

Every member is resolved to one output target before any member builds:

1. `<Job target>` (`member override`)
2. `<Jobs target>` (`composition target`)
3. auto-detection (`auto-detected`): among the member's Reverb 2.0 targets. For a `.waj`, these are the targets the job declares (resolved by name in its Stationery), preferring its `build="True"` ones. For a `.wep`/`.wrp`, these are the project's targets. Exactly one candidate must remain.

Log: `Member '<name>': output target '<target>' (<format>, <source>).` Failures (all before any build):

```text
Member 'admin' has 2 active compose-capable targets: 'Web Help', 'Online Docs'. Select one with the composition-wide target (<Jobs target="...">) or this member's <Job target="..."/> attribute.
Member 'admin' target 'Print PDF' uses PDF - XSL-FO, which does not support composition. The composition needs a WebWorks Reverb 2.0 (compose-capable) target.
Member 'admin' has no compose-capable output target (...). The composition needs a WebWorks Reverb 2.0 (compose-capable) target on every member.
Composition members must all use the same output format; found: 'shell' -> WebWorks Reverb 2.0; 'admin' -> PDF - XSL-FO. ...
Member 'admin': Target "Web Help" is not defined by the job's stationery (<path>). ...
```

Target names can differ between members; the format must be the same. The last message is the `.waj` stationery error (`job-file-guide.md` § Errors). During auto-detection it appears only when every declared target is missing.

When composing, a deployed group whose record shows a different format name or version than the shell's is warned about and skipped: `Member '<m>' group '<g>': the output deployed at the destination was published by <format> <version>, but this composition's shell uses <format> <version>, so it cannot be included. ...` The recorded version is the Base Format Version of the format files that generated the output, not the version of the ePublisher that ran: output generated with a 2026.1 format pack (2027.1+) records `2026.1`, composes with a shell generated with 2026.1 format files, and is skipped by a 2027.1 shell. The warning ends `Rebuild and redeploy it with the shell's Base Format Version, then run this composition again.` (2027.1+; `... with the current version, ...` through 2026.1). When every deployed group is skipped, the run ends with the error `Nothing to compose at destination '<name>'`. Records that predate format identity are accepted.

## Deploy Scope

| Value | Deploys | For |
|-------|---------|-----|
| `everything` | All output (default) | standalone sites |
| `groups` | Content groups and their records, no site files | parcels |
| `shell` | Site files and the shell record (`wwcomposition-shell.xml`), no groups | the shell |

Set it with the project's `<Format DeployScope>` (Target Settings **Deploy**), the `.waj` `<Target deployScope>`, or `--deployscope`. `--deployscope` wins over the `.waj` attribute, which wins over the project. A composition ignores `--deployscope` and scopes built members by role. A scoped deploy, or a scoped Clean (`-l`, `cleanOutput`), touches only its own slice of the destination. Groups are attributed to slices by their output folder names.

## Destinations

A destination name resolves in this order (first hit wins; an inline definition replaces a same-named one entirely):

1. The job file's own `<DeploySettings>`: a direct child of `<Job>` in a `.waj`, or inside `<Destination>` in a `.wacj`
2. `--deploysettings=<file>`
3. The workspace settings: the first `automap-workspace.xml` in the job file's folder or above it. Its own entries come first, then those of the file it names in `<DeploySettings file="...">`.
4. `deploy.prefs` (per Windows user, shared with Designer and Express)

```xml
<DeploySettings>
  <DeploySetting Name="ProductionMirror" Action="s3">
    <Configuration Value="s3://docs-bucket/product" Region="us-east-1" Distribution="E2EXAMPLE" />
  </DeploySetting>
</DeploySettings>
```

- The schema is the `deploy.prefs` entry schema. Job files, `--deploysettings` files, and `automap-workspace.xml` allow `Action="file"`, `Action="s3"`, and `Action="platform"` ([WebWorks Platform](#webworks-platform-20271), 2027.1+). Any other action fails at load, before any build: `Inline destination definition '<n>' in <source> uses the action '<a>'. Only Folder ('file'), WebWorks Platform ('platform') and Amazon S3 ('s3') definitions may be embedded in job files.` (2027.1+), or `... Only folder ('file') and Amazon S3 ('s3') definitions may be embedded in job files.` (through 2026.1).
- `-d`/`--deployfolder` bypasses names. `--destination=<name>` replaces every built target's destination name, then resolves it as above. It is ignored when `-d` is given.
- An unreadable `automap-workspace.xml` stops the run.
- Log lines: `Destination '<name>' resolved from <source>.`, where source is the composition job's inline definitions, the `--deploysettings` file `'<path>'`, the workspace settings file `'<path>'`, or the workspace deploy settings file `'<path>'`. **No line means `deploy.prefs`.**
- When an inline or `--deploysettings` definition differs from a same-named `deploy.prefs` entry, the run warns: `Inline destination definition '<n>' (from <source>) shadows a different definition of the same name in deploy.prefs; using the inline definition.` Shadowing a workspace entry is silent.
- An undefined name on a `.wacj` is an error before any member build: `Destination '<name>' is not defined in deploy.prefs, the workspace settings, the --deploysettings overlay, or inline in the composition job.` On a target build, a deploy failure is an error and makes the exit status non-zero. A deploy failure warns and exits 0 (through 2025.1).
- On a target build, a failed deploy logs `Deployment failed.` and then the reason. An undefined name: `Deploy destination "<name>" is not defined in deploy.prefs, the job file or its workspace. Define it in one of them, or choose another deploy destination for the output target.` A target with no destination: `Output target "<t>" has no deploy destination. Choose one under Deploy to, in the project's Target Settings or in the AutoMap job.` (2027.1+). Both read `Cannot find the deploy setting "<name>" in preferences.` (through 2026.1).

## Amazon S3 and CloudFront

An S3 destination stores a bucket URI (`s3://bucket` or `s3://bucket/prefix`), a region, an optional AWS profile, an optional CloudFront distribution ID, and **Dry run**. It stores no keys: credentials come from the AWS SDK chain (profile, environment, instance role) on the deploying machine.

- `Cache-Control`: `no-cache` for `*.html`/`*.xml`; `public,max-age=300,stale-while-revalidate=86400` for top-level `scripts/` and `css/`; `public,max-age=31536000,immutable` for everything else.
- With a distribution, a deploy invalidates its no-cache uploads and any cached file whose content changed. Root files are invalidated exactly; a top-level directory collapses to `<dir>/*`. A compose issues one invalidation.
- `knowledge-*.zip` files are never uploaded.
- An S3 compose downloads the shell record, the compose surface, and each parcel's records and `sitemap-pages.xml` into `<.wacj folder>\.compose-staging\<name>\`. It composes there, then uploads what changed.

## WebWorks Platform (2027.1+)

A WebWorks Platform destination deploys an output target's output to an organization on the WebWorks Platform as an Output, and in the same deploy sends the target's Knowledge Files to the Assistant linked to that Output. The link lives on the Platform's Output, not in the target: Designer and Express set it with **Target > Publish to WebWorks Platform...**, which also creates the destination and names a new Output and its address, or it's set on the Platform. A deploy never changes it. AutoMap has no Publish command; it deploys. The destination stores no token, so job files and workspaces may define it:

```xml
<DeploySetting Name="Hosted" Action="platform">
  <Configuration Value="https://platform.webworks.com" Organization="org_…" />
</DeploySetting>
```

- `Value` is the Platform's address; empty means `https://platform.webworks.com`. It must be https (plain http only on a loopback address); otherwise nothing is sent and the deploy fails with `The WebWorks Platform address <url> must start with https://; ePublisher sends its tokens over https only.` `Organization` is the organization's id; without it, the deploy goes to the organization of the token in use. `DryRun="true"` makes the destination dry.
- **Token.** `WEBWORKS_PLATFORM_TOKEN` is used when it is set. Otherwise the deploy uses the connection saved for the Windows user that runs AutoMap, created with **Connect** in the destination's dialog and approved in the browser by the person connecting, signed in as an owner or admin of the organization. A saved connection belongs to the user who connected, on that computer. A scheduled task, service, or CI build that runs under another account can't see it and can't approve a browser prompt: set `WEBWORKS_PLATFORM_TOKEN` in its environment. Never print or log the token.
- Neither available: `Not connected to WebWorks Platform. Use Connect, or set WEBWORKS_PLATFORM_TOKEN.` A rejected variable: `The WebWorks Platform refused the token in WEBWORKS_PLATFORM_TOKEN: it is invalid or has been revoked. Update WEBWORKS_PLATFORM_TOKEN with a current token.` A rejected saved connection: `The WebWorks Platform refused the saved connection to <org>: it is invalid or has been revoked. Use Connect to connect again.` A token of another organization: `The deploy destination on <url> is for the organization <id>, but the token in use belongs to "<name>" (<id>). ...`
- Each deploy replaces the whole Output, so deploy scope doesn't apply (`The WebWorks Platform destination deploys the whole output; the deploy scope (<scope>) does not apply.`), and Clean (`-l`, `cleanOutput`) does nothing (`Nothing to clean on the WebWorks Platform: each deploy replaces the whole Output.`). Only files the Platform doesn't already have are uploaded.
- A deploy logs `WebWorks Platform at <url>: organization "<name>" (<id>), connection "<c>"`, with `, token from WEBWORKS_PLATFORM_TOKEN` when the variable is used, then `Deploying <n> file(s) and <k> Knowledge archive(s), <size> in all, to the WebWorks Platform.`, `Uploaded <i> of <n> file(s).`, and `The deploy is live at <url> (<visibility>): <u> file(s) uploaded, <r> reused.` The Output's address opens the target's entry point when that file is deployed and is an HTML page or a PDF; otherwise the log has one line saying why: `"<path>" is not sent as the page the Output's address opens: it is not one of the files deployed.` or `"<path>" is not sent as the page the Output's address opens: it is not a page a browser opens.`
- Knowledge Files, after the live line: `The Knowledge Files are queued for the Assistant.`, `The Assistant already has these Knowledge Files.`, `The Knowledge Files were not sent to an Assistant: the Output has no linked Assistant, or a newer deploy replaced this one.`, `The Knowledge Files are on their way to the Assistant; ...`, or the warning `The Assistant did not take the Knowledge Files (<state>). The Output's page on the WebWorks Platform says why.`
- A failed deploy logs `Deployment failed.` with the reason, is an error (exit 1), and leaves the live Output unchanged. A deploy it had opened is cancelled: `Cancelled deploy <id> on the WebWorks Platform; the live Output is unchanged.`
- A composition can't compose against it: `Destination '<n>' (WebWorks Platform) is not supported for composition; composition supports Folder and Amazon S3 destinations.`

## Dry Run

The destination's **Dry run** setting makes every run report what it would deploy and change nothing: an S3 destination prints its DELETE/PUT/INVALIDATE operations without calling AWS. `--dryrun` forces that for one run; no switch forces a dry destination live. On a target build, `--dryrun` makes S3 and WebWorks Platform (2027.1+) destinations dry and skips other transports: `Dry run (--dryrun): skipping deployment of target "<t>" to "<d>" (the '<action>' transport has no dry-run support).`

A dry WebWorks Platform deploy (2027.1+) still needs a token: it checks the token and the organization, then prints `Dry run: would deploy output target "<t>" as an Output of "<org>": <n> file(s), <size>; nothing is opened or uploaded.` and, per Knowledge archive, `Dry run: would send Knowledge archive <file> (<size>) to the Assistant <id>.`

On a `.wacj`, member builds run with `--dryrun`, and then:

| Destination | Compose |
|-------------|---------|
| Amazon S3 | `Dry run (--dryrun): forcing destination '<n>' dry for this run.` (2027.1+), `... forcing S3 destination '<n>' dry for this run.` (through 2026.1). GETs print `(skipped: dry run)`, so nothing is downloaded: the compose runs on whatever a previous live run left in `.compose-staging`. With no previous live run there's no shell record, and the run fails. |
| Folder or other | `Dry run (--dryrun): destination '<n>' has no dry-run support (the '<action>' transport); skipping the compose.` (2027.1+), `... destination '<n>' is composed in place (the '<action>' transport has no dry-run support); skipping the compose.` (through 2026.1). Exit 0. |

So a dry run checks member selection, member builds, and destination resolution. To rehearse a folder compose, point a scratch destination at a copy of the folder and run for real.

## Compose Errors and Warnings

- `The destination has no deployed shell record (wwcomposition-shell.xml): <path>` → rebuild and redeploy the shell member to that destination.
- `Destination '<n>' folder does not exist: <path>`.
- `The shell member's Sitemap Base URL is not set, so the composed sitemap.xml lists no sitemaps. ...` or `The deployed shell record does not include the Sitemap Base URL, ...` (warnings) → set Target Settings > SEO > Sitemap Base URL on the shell target, rebuild and redeploy the shell, then compose again.
- Folder destinations only: a warning when one Landmark ID appears in more than one group. Up to 10 IDs are listed, then `<n> more landmark IDs appear in more than one group.`
- Pre-build checks run in this order: member files exist → output target selection and same-format check → destination resolution → federated-member destination warnings. Member builds start only after all of them pass.
- Member build output is copied into the composition log at Info severity, with its `[WARN]`/`[ERROR]` markers intact. The composition's closing count (`<n> group(s) composed, <w> warning(s), <e> error(s) reported.`) leaves those copied lines out. The wrapper's scan counts them.

## Administrator

- **File > New Job > Compose published parcels into a website (Composition Job)** creates `<jobs folder>\<name>\<name>.wacj` and opens the composition editor.
- Editor ↔ grammar: the **Member Jobs** grid (Member, Role, Build) ↔ `<Job path role build>`. The read-only **Target** column appears when a member has `target=`. **Output target:** (default **(automatic)**, Reverb 2.0 target names only) ↔ `<Jobs target>`. **Destination:** ↔ `<Destination>`. **Merge Settings** Automatic/Custom ↔ `<MergeSettings>`.
- **Add...** lists the Jobs folder's publishing jobs. **Browse...** accepts `*.waj;*.wep;*.wrp`.
- Saving keeps nested `<TOC>`, inline `<DeploySettings>`, and XML comments.
- Destination lists label each entry by where it is defined: workspace destinations have no label, others show `<name> (this job)` (inline), `<name> (local)` (`deploy.prefs`), or `<name> (not defined on this computer)`. The name is kept on save; the label describes only this computer.

## Tooling

```bash
python scripts/parse-job.py composition.wacj                 # members, role, build, selected target, TOC spec, destination; --json adds "kind": "composition"
python scripts/validate-job.py --check-members composition.wacj   # grammar, plus member files and .waj member target/destination cross-check
python scripts/list-job-targets.py composition.wacj          # one line per member: selected target and its source
python scripts/create-job.py --template --composition > config.json
python scripts/create-job.py --config config.json --output composition.wacj   # --output relative to the current directory
```

Fixtures: `tests/fixtures/composition-federation/composition.wacj` (valid) and `tests/fixtures/composition-invalid/broken.wacj` (invalid cases).
