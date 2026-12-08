# Version Compatibility

Check the user's ePublisher version before recommending anything listed here. Two ways to find it: the installation folder name (`scripts/resolve-version-root.py`) or the project's `RuntimeVersion`, which is the version that last saved it. Never suggest a feature to users on a version earlier than the one it's listed under.

## Features by Version

### ePublisher 2027.1 (pre-release)

**Input adapters:**

- Markdown adapter: variable names may contain `-` (`$product-name;`), and a list item's indented continuation paragraph is substituted; tab-indented code blocks are no longer substituted (see the markdown-integration skill's `references/integration-patterns.md`)

### ePublisher 2026.2 (pre-release)

**Formats:**

- PDF - XSL-FO: a failed Apache FOP run is a build error, including when it leaves a partial PDF (EPUB3113). Projects that override `compile.xsl` need the same change in their override. See the pdf-xslfo skill's `references/fop-engine.md`.

### ePublisher 2026.1

**Projects, Designer and Express** (see `project-parsing-guide.md` § Origin and Synchronization):

- Designer opens, builds, synchronizes, and deploys `.wrp` projects, in an Express-style window (Document Manager, synchronization prompt, no Style Designer, no Preview). Its Open dialog lists `.wep` and `.wrp` under **ePublisher Project Files**. Double-clicking a `.wrp` opens Express when installed and Designer otherwise. Earlier versions open a `.wrp` only in Express.
- Designer **File > New Project from Stationery...** creates a `.wrp` from a `.wxsp` or a `.wep`.
- Designer **File > Save as Express Project...** creates a `.wrp` linked to the current `.wep`. Its "Include source documents, groups, and Merge Settings" checkbox is off by default.
- Opening a `.wxsp` (double-click, command line, File > Open) starts New Project from Stationery with it pre-selected. Earlier versions raise an unhandled error.
- A project can use a `.wep`/`.wrp` as its origin (no `.base` snapshots; see `file-resolver-guide.md`).
- Stationery synchronization keeps non-empty local Target Settings values instead of overwriting them.
- Style Designer multi-select (Ctrl/Shift-click) for bulk edits. Values that differ show blank, and `[Prototype]` is excluded from a multiple selection.

**AutoMap and deployment** (see the automap skill's `references/composition-jobs.md` and `references/job-file-guide.md`):

- `useAsStationery="True"` on a job's `<Project>` uses a live `.wep`/`.wrp` as the stationery.
- Federated parcel composition (Reverb 2.0): `.wacj` composition jobs, per-target deploy scope (`<Format DeployScope>`, `--deployscope`; Everything / Groups / Shell), and `wwcomposition*` deployed records.
- Amazon S3 + CloudFront deploy destinations, and `--dryrun`.
- Inline destination definitions in `.waj`/`.wacj` (`<DeploySettings>`) and the `--deploysettings` overlay file.
- AutoMap workspaces (`automap-workspace.xml` destinations; `--addworkspace`, `--removeworkspace`, `--listworkspaces`): build 4785 and later.
- A `.wacj` passes its run-wide switches (`-s`, `-c`, `-u`, `-q`, `-f`, `--skip-reports`) to its `build="true"` member builds: build 4785 and later (`--dryrun` from the first 2026.1 build).
- A failed deploy is an error and sets the exit status. Earlier versions warned and exited 0.

**Formats:**

- PDF - XSL-FO compiles with Apache FOP 2.11 (2022.1–2025.1 use FOP 2.8). A missing PDF is a build error, and only FOP's warning and error lines log as warnings. In earlier versions the build reports success, and all FOP output is logged as warnings. See the pdf-xslfo skill's `references/fop-engine.md`.
- WebWorks Reverb 2.0 ships `Pages\sass\custom.scss` (see the reverb2 skill).

**Input adapters:**

- Markdown adapter: YAML front matter becomes markers; simple-form marker names with spaces or a leading underscore, empty marker values, and `=` or `;` inside quoted values; list and blockquote markers land on the first paragraph; the Markdown++ output format writes inline markers back inline (see the markdown-integration skill's `references/integration-patterns.md`)
