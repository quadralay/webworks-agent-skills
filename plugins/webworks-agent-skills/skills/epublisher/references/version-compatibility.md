# Version Compatibility

One plugin serves every supported ePublisher version, from 2024.1 on. Content that is not true for all of them carries a version marker. This file says how to find the version in use, how to read the markers, and which versions and builds the markers name.

## Find the Version in Use

Two versions matter, and they can differ:

- **Installed build**, such as `2026.1.4788`. It governs the products: Designer, Express, AutoMap and its options, and the input adapters.
  - `WebWorks.Automap.exe --version` prints it (2025.1+).
  - The automap skill's `scripts/Find-AutomapInstallation.ps1 -ShowBuild` prints the CLI path, whose version folder names the version, and `Build: <n>`.
  - `scripts/resolve-version-root.py` finds the installation folder when AutoMap is not installed.
- **Base Format Version** of the project. It governs the format files a target builds with: transforms, page templates, and target settings.
  - It is `FormatVersion` on `<Project>`. `{Current}` means the project builds with the installed version's formats, so the installed build applies.
  - `scripts/parse-targets.py --version <project>` prints it. For `{Current}` it prints `RuntimeVersion`, the version that last saved the project.
  - A Base Format Version older than the installation builds with that version's format library (`file-resolver-guide.md` § Format Version). Format content marked newer than the Base Format Version does not apply to that project, whatever is installed.

When neither can be read (no installation and no project at hand), ask the user which version they run.

## Read the Markers

| Marker | Meaning |
|--------|---------|
| `(2026.1+)` | True from that version on |
| `(2026.1.4788+)` | True from that build on |
| `(through 2025.1)`, `(through 2026.1.4787)` | True up to and including that version or build, and not after it |
| `> **Applies to ePublisher 2026.1 and later.**` at the top of a file | The whole file is `(2026.1+)` |
| `2026.1.next` in place of a build | The next build of that version, which has no number yet and is not released |
| No marker | True for every supported version |

- Ignore content marked newer than the version in use, and content marked `through` an older one.
- When the user asks for something their version lacks, say which version or build it needs. Don't describe it as available.
- A version or build listed below as **not yet released** can't be installed by a customer. Don't offer it as an upgrade.

## Versions and Builds

Newest first. Every version or build a marker names has an entry here (`scripts/check-version-markers.py` in the repository checks this).

### ePublisher 2027.1

Not yet released.

**AutoMap and deployment** (see the automap skill's `references/composition-jobs.md`):

- WebWorks Platform deploy destinations (`Action="platform"`), allowed in job files, `--deploysettings` files and workspaces, and not in compositions. The token comes from `WEBWORKS_PLATFORM_TOKEN` or the running Windows user's saved connection. `--dryrun` makes them dry.
- An undefined destination, or a target with none, logs its own message on the AutoMap and Express command lines, in place of `Cannot find the deploy setting "<name>" in preferences.`
- The `--dryrun` compose lines name the destination without its type.
- WebWorks Platform destinations: destination lists name the organization, and `WEBWORKS_PLATFORM_TOKEN` may hold a token per organization, separated by `;` (see the automap skill's `references/cli-reference.md`)
- WebWorks Platform: the Platform address must be https; Designer and Express have **Target > Publish to WebWorks Platform...**, and the Output's Assistant link lives on the Platform (see the automap skill's `references/composition-jobs.md` § WebWorks Platform)

**Formats:**

- PDF - XSL-FO: the Table style option `wide-content-page-style` (**Page style when wider than the page**) moves a table that is wider than its page to pages of another Page style, such as a landscape one (see the pdf-xslfo skill, § Page Styles and Landscape Pages)
- Format packs: a project's `FormatVersion` can name a Base Format Version, which builds with its newest installed pack (the project follows it), or a pack version such as `2026.1.4788` (the project is pinned). Designer's Project Settings lists the installed packs, and Designer asks before a project whose `RuntimeVersion` is not the running version moves to the running version's formats. Before `FormatVersion` changes, Designer's Override Check lists the overrides whose format file differs between the two sets of formats. A project records the formats it was last generated with (`GeneratedFormatVersion`), and Designer offers to pin a project with format overrides when the pack it follows is another one. An internal format pack, a test build that was not released, is named with `(internal)` and logs a warning at each generation (see `file-resolver-guide.md` § Format Version). Reverb 2.0 output generated with a format pack records the pack's Base Format Version as its format version, which a composition compares with its shell's (see the automap skill's `references/composition-jobs.md`).
- WebWorks Reverb 2.0: served help takes its Assistant and Platform address from `_ww/output.json` when a WebWorks Platform Output answers, so the Assistant ID is optional there; the AI tab stays hidden until the help has an Assistant; readers see one neutral line when it can't answer, with the reason in the console (see the reverb2 skill's `references/runtime-rendered-ui.md`).

**Input adapters:**

- Markdown adapter: variable names may contain `-` (`$product-name;`), and a list item's indented continuation paragraph is substituted; tab-indented code blocks are no longer substituted (see the markdown-integration skill's `references/integration-patterns.md`)

**AutoMap:**

- `--installformatpack=<pack version or zip file>` installs a format pack, downloading a published pack when given its version, and `--removeformatpack=<pack version>` removes one (see the automap skill's `references/cli-reference.md`).
- An error in any target, or a `-t` name that doesn't exist, makes AutoMap exit 1. Only errors after the last target started count (through 2026.1). A command line AutoMap can't use (an unknown option, no file or more than one, or a file that is neither a project nor a job) also exits 1, and builds nothing. It exits 0, and an unknown option after the file doesn't stop the build (through 2026.1). See the automap skill's `references/cli-reference.md` § Exit Codes.

### ePublisher 2026.1

The latest released version, and the one to recommend for an upgrade.

**Builds that added something:**

- `2026.1.next`, not yet released. PDF - XSL-FO: a failed Apache FOP run is a build error by its exit code, including when it leaves a partial PDF (EPUB3113). Projects that override `compile.xsl` need the same change in their override. See the pdf-xslfo skill's `references/fop-engine.md`.
- `2026.1.4788`. PDF - XSL-FO: the `PDFLinks` pipeline and the **Links between PDF files open in** setting; links between per-document and per-group PDFs work (see the pdf-xslfo skill).
- `2026.1.4787`. WebWorks Reverb 2.0: the Assistant's storage notice (see the reverb2 skill's `references/runtime-rendered-ui.md`).
- `2026.1.4785`. AutoMap workspaces (`automap-workspace.xml` destinations; `--addworkspace`, `--removeworkspace`, `--listworkspaces`). A `.wacj` passes its run-wide switches (`-s`, `-c`, `-u`, `-q`, `-f`, `--skip-reports`) to its `build="true"` member builds.

**Projects, Designer and Express** (see `project-parsing-guide.md` § Origin and Synchronization):

- Designer opens, builds, synchronizes, and deploys `.wrp` projects, in an Express-style window (Document Manager, synchronization prompt, no Style Designer, no Preview). Its Open dialog lists `.wep` and `.wrp` under **ePublisher Project Files**. Double-clicking a `.wrp` opens Express when installed and Designer otherwise. A `.wrp` opens only in Express (through 2025.1).
- Designer **File > New Project from Stationery...** creates a `.wrp` from a `.wxsp` or a `.wep`.
- Designer **File > Save as Express Project...** creates a `.wrp` linked to the current `.wep`. Its "Include source documents, groups, and Merge Settings" checkbox is off by default.
- Opening a `.wxsp` (double-click, command line, File > Open) starts New Project from Stationery with it pre-selected. Opening one raises an unhandled error (through 2025.1).
- A project can use a `.wep`/`.wrp` as its origin (no `.base` snapshots; see `file-resolver-guide.md`).
- Stationery synchronization keeps non-empty local Target Settings values instead of overwriting them.
- Style Designer multi-select (Ctrl/Shift-click) for bulk edits. Values that differ show blank, and `[Prototype]` is excluded from a multiple selection.

**AutoMap and deployment** (see the automap skill's `references/composition-jobs.md` and `references/job-file-guide.md`):

- `useAsStationery="True"` on a job's `<Project>` uses a live `.wep`/`.wrp` as the stationery.
- Federated parcel composition (Reverb 2.0): `.wacj` composition jobs, per-target deploy scope (`<Format DeployScope>`, `--deployscope`; Everything / Groups / Shell), and `wwcomposition*` deployed records.
- Amazon S3 + CloudFront deploy destinations, and `--dryrun`. A `.wacj` passes `--dryrun` to its member builds from the first 2026.1 build.
- Inline destination definitions in `.waj`/`.wacj` (`<DeploySettings>`) and the `--deploysettings` overlay file.
- A failed deploy is an error and sets the exit status. A failed deploy warns and exits 0 (through 2025.1).

**Formats:**

- PDF - XSL-FO compiles with Apache FOP 2.11 (2022.1–2025.1 use FOP 2.8). A missing PDF is a build error, and only FOP's warning and error lines log as warnings. The build reports success without the PDF (through 2025.1). All FOP output is logged as warnings (through 2025.1). See the pdf-xslfo skill's `references/fop-engine.md`.
- WebWorks Reverb 2.0 ships `Pages\sass\custom.scss` (see the reverb2 skill).

**Input adapters:**

- Markdown adapter: YAML front matter becomes markers; simple-form marker names with spaces or a leading underscore, empty marker values, and `=` or `;` inside quoted values; list and blockquote markers land on the first paragraph; the Markdown++ output format writes inline markers back inline (see the markdown-integration skill's `references/integration-patterns.md`)

### ePublisher 2025.1

**AutoMap:**

- `--version` / `-v` prints the installed build, and `--skip-reports` skips the report pipelines (see the automap skill's `references/cli-reference.md`).

### ePublisher 2024.1

The oldest supported version. Content with no marker is true from this version on.
