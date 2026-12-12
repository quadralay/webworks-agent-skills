# File Resolver and Override Hierarchy

How ePublisher finds a format file (template, stylesheet, transform, image) when a project builds, and where to put a customized copy.

## Project Layout

```
<project-dir>/
├── <name>.wep | .wrp          # project file (.wxsp for a Stationery)
├── Targets/<TargetName>/      # target-level overrides
├── Formats/<FormatName>/      # format-level overrides
├── Formats/<FormatName>.base/ # snapshot; only in a Stationery or a project created from one
├── Formats/Shared/            # project-level overrides of shared transforms
├── Plugins/                   # .weplugin packages (deprecated Reverb skins)
├── Files/                     # project files (wwprojfile: scheme)
├── Logs/<TargetName>/generate.log
└── Output/<TargetName>/       # default when <OutputDirectory> is absent
```

`<TargetName>` is the `<Format TargetName>` attribute and `<FormatName>` is `<Format Name>` (see `project-parsing-guide.md`). The target folder is named by target name, never by `TargetID`, and has no format-name level beneath it.

## Project File Extensions

| Extension | Created by | Opened by |
|-----------|------------|-----------|
| `.wep` | Designer | Designer |
| `.wrp` | Express; Designer's **New Project from Stationery** and **Save as Express Project** (2026.1+) | Express; Designer (2026.1+) |
| `.wxsp` | **Save as Stationery** | Not opened as a project. 2026.1+: opening one starts New Project from Stationery with it pre-selected |

`.wep` and `.wrp` share one file format; the difference is whether the project has an `<Origin>` (see `project-parsing-guide.md`). A `.wrp` opened in Designer (2026.1+) keeps the Express window: Document Manager, the synchronization prompt, no Style Designer, no Preview. Style Designer, Preview, Save as Stationery and Save as Express Project are Designer-only for `.wep` projects. A `.wrp` opens only in Express (through 2025.1). Designer has no New Project from Stationery (through 2025.1).

## Resolution Order

Format files are referenced through URI schemes. Each level is probed in order and the first existing file wins.

**`wwformat:` (format files: `Pages/`, `Transforms/`, images, SCSS):**

1. `<project>\Targets\<TargetName>\`
2. Target plugins (`<project>\Plugins\Targets\<TargetName>\*.weplugin`, expanded into the workspace)
3. Format plugins (`<project>\Plugins\Formats\<FormatName>\*.weplugin`, expanded into the workspace)
4. `<project>\Formats\<FormatName>\`
5. `<project>\Formats\<FormatName>.base\`
6. The installed format library: `<VersionRoot>\Formats\<FormatName>\` (see [Format Version](#format-version) for which installation)

**`wwtransform:` (shared transforms such as `common/pages/pagetemplate.xsl`):**

1. `<project>\Targets\<TargetName>\Shared\`
2. Target plugins, then format plugins (their `Shared\`)
3. `<project>\Formats\<FormatName>\Shared\`
4. `<project>\Formats\Shared\`
5. `<project>\Formats\<FormatName>.base\Shared\`
6. `<VersionRoot>\Formats\<FormatName>\Shared\`, then `<VersionRoot>\Formats\Shared\`

`Formats\Shared\` is not an output format. It holds transforms, locale files, and other resources that every format references through `wwtransform:`. Other schemes: `wwhelper:` (see [Helpers](#helpers)), `wwadapter:` (`Adapters\`), `wwprojfile:` (project `Files\`), `wwprojoutput:` (target output directory), `wwprojdata:` (target Data directory).

### Helpers

`wwhelper:` resolves external tools and their configuration, such as Apache FOP and its `apache-fop-<version>.xconf`. Order:

1. `<project>\Targets\<TargetName>\Helpers\`
2. Target plugins, then format plugins (their `Helpers\`)
3. `<project>\Formats\<FormatName>\Helpers\`
4. `<project>\Formats\Helpers\`
5. The installation's `Helpers\` (`<VersionRoot>\Helpers\`)

Helpers have no `.base` level. The resolver also probes `<VersionRoot>\Formats\<FormatName>\Helpers\` and `<VersionRoot>\Formats\Helpers\` before level 5, but the installation ships neither. Save as Stationery copies the project's `Formats\Helpers\` into the Stationery. Sources: `Publish/Core/Engine/EngineTargetFormat.cs` (`RegisterSchemeBaseUris`), `Publish/Core/Format/FormatLibraryInfo.cs` (`CreateUriMapper`), `Publish/Core/Format/FormatFactory.cs` (`HelpersDirectoryPath`), `Publish/Core/Project/FormatTarget.cs` (plugin directories).

Matching is case-insensitive (Windows file probes), but the relative path below the level root must otherwise equal the installation path exactly: same folder names, same depth, same file name. A file at `Formats\WebWorks Reverb 2.0\Connect.asp` (missing `Pages\`) or under `Formats\WebWorks Reverb\` (wrong format name) is never found, and the build silently uses the next level.

## Choosing the Override Level

- **One target only** → `Targets\<TargetName>\<relative path>`
- **Every target of that format** → `Formats\<FormatName>\<relative path>`
- **A shared transform** → `Formats\Shared\<relative path>` (all formats), `Formats\<FormatName>\Shared\<relative path>` (one format), or `Targets\<TargetName>\Shared\<relative path>` (one target)
- Never edit `<VersionRoot>\Formats\`; an upgrade or repair overwrites it.
- Never hand-edit a `.base` folder; Save as Stationery regenerates it.

Copy with `scripts/copy-customization.py`, which checks that the destination mirrors the source's path under `Formats\` and creates the folders:

```bash
python scripts/copy-customization.py \
  --source "C:\Program Files\WebWorks\ePublisher\2026.1\Formats\WebWorks Reverb 2.0\Pages\Connect.asp" \
  --destination "C:\projects\my-proj\Formats\WebWorks Reverb 2.0\Pages\Connect.asp"
```

Options: `--force` (overwrite), `--dry-run`, `--validate-only`, `--installation-root <VersionRoot>`, `--verbose`. Exit codes: 0 success, 1 invalid arguments, 2 source not found, 3 invalid destination path, 4 copy failed.

Find `<VersionRoot>` with `scripts/resolve-version-root.py [--project-file <project>] [--version <ver>] [--path-only]` (checks `AUTOMAP_EXE_PATH`, then the Designer registry key, then the AutoMap registry key; exit 0 found, 1 not found, 2 invalid arguments). It prints JSON with `versionRoot`, `formatsDir`, `adaptersDir`, `helpersDir`, and `has*` flags.

## `.base` Snapshots

Only **Save as Stationery** creates `<FormatName>.base\` folders: a snapshot of each used format, taken from the installation and the project's overrides at save time. Creating a project from an origin copies the origin's `Files\`, `Formats\`, `Targets\`, and `Plugins\` folders verbatim, so:

| Origin | `.base` in the new project | Consequence |
|--------|----------------------------|-------------|
| `.wxsp` Stationery | Yes | Builds from the snapshot; tolerates a different installed format library |
| `.wep`/`.wrp` (Save as Express Project, AutoMap `useAsStationery="True"`, 2026.1+) | Only if the origin had them; a design `.wep` has none | Resolves from the installation (level 6); the origin and a compatible installation must stay reachable |
| None (a design `.wep`) | No | Resolves from the installation |

Project `Formats\` and `Targets\` overrides still win over `.base`. Installing a newer build of the same release updates level 6 but not `.base`, so a project built from an older `.wxsp` keeps the older format files until the Stationery is saved again from its design project. When output lacks a fix the update should have brought, check whether the file resolves from `.base`.

## Format Version

The `<Project>` element carries `RuntimeVersion` and `FormatVersion`:

- `RuntimeVersion` is rewritten on every save with the saving application's version. It does not select format files.
- `FormatVersion="{Current}"` uses the running installation's `Formats\` library.
- Any other value (e.g. `FormatVersion="2020.2"`) uses that version's side-by-side installation's `Formats\` library, falling back to the current one if that version isn't installed.
- Installed format packs come first (2027.1+). A format pack is the format files and adapter content of one build of a Base Format Version, named by that build (`2026.1.4788`) and installed as a complete folder, `%ProgramData%\WebWorks\ePublisher\Format Packs\<pack version>\` with `Formats\`, `Adapters\`, and `manifest.json`.
  - A Base Format Version (`FormatVersion="2026.1"`) builds with its newest installed pack: the project *follows* that version. With no installed pack of that version, the side-by-side library applies as above.
  - A pack version (`FormatVersion="2026.1.4788"`) builds with exactly that pack: the project is *pinned* to it. When the pack isn't installed, or needs a newer ePublisher build, nothing is generated and the log names the pack (`The project uses format pack <version>, which is not installed on this computer. Install the format pack (as an administrator: WebWorks.Automap.exe --installformatpack=<version>), or change the project's Base Format Version.`). That command downloads the pack when it is published; see the automap skill's `references/cli-reference.md` § Format Pack Commands.
  - `generate.log` names the pack in use in its first lines and says which way the project selects it: `Using format pack <version>. The project follows the newest installed format pack of <Base Format Version>.` or `Using format pack <version>. The project is pinned to this format pack.` AutoMap writes the same lines to the console. Formats that have no build number log `Using base format version <version>.`
  - Designer and Express show the same at the right end of the status bar while a project is open: `Formats 2026.1.4788`, or `Formats 2026.1.4788 (ePublisher 2027.1.4797)` when the pack isn't the running build's own. **Help** > **About WebWorks ePublisher** lists the packs on the computer. A list too long for the box gives the count and names only the newest packs, ending in `...`, such as `Format packs (6): 2027.1.4801, 2026.1.4790, ...`; **Project Settings** lists them all.
  - Designer and Express ask, when a project is opened, whether to download and install a pinned pack that isn't installed. **Yes** starts the same program again with `--installformatpack=<pack version>`, as an administrator when the folder of installed packs needs one (Windows asks for permission), and the open projects then build with the pack without being reopened. **No** opens the project, which can't be generated until the pack is installed. They don't ask while an open project is generating or synchronizing.
  - AutoMap's `--installformatpack` installs a pack and `--removeformatpack` removes one (automap skill, `references/cli-reference.md`).
  - An *internal* format pack is one that was not released, such as a test build installed to verify a fix; its `manifest.json` has `"internal": true`. A project follows or is pinned to it like any other pack, so a project that follows builds with the newest installed pack of its version even when that pack is internal. Every generation with it logs a warning (`Format pack <version> is an internal format pack: a test build of the formats that was not released.`). Designer's list and note, the status bar (orange text), and the About box name it as `2026.1.4790 (internal)`; `FormatVersion` holds the plain pack version, never the mark. To stop a project from building with one, remove the pack or pin the project to a released pack.
  - Designer's **Project Settings** > **General** > **Base format version** lists each Base Format Version followed by its installed packs and writes the selection to `FormatVersion`. A note under the list says which it is (`Follows the newest installed format pack of 2026.1, now 2026.1.4788.` or `Pinned to format pack 2026.1.4788.`). A pin whose pack can't be used stays in the list, in red.
  - When Designer opens a project whose `RuntimeVersion` is not the running version, it asks before a `{Current}` project moves to the running version's formats (**No** sets `FormatVersion` to that `RuntimeVersion`), and offers to pin a project that has format overrides. When it opens a project whose pack can't be used, it shows the reason and leaves `FormatVersion` as it is.
  - `<Project GeneratedFormatVersion>` records the formats the project was last generated with: a pack version, or a Base Format Version for formats that have no build number. Generation sets it before the first transform runs, so transforms read the pack in use from `$GlobalProject`. It reaches the file when Designer or Express saves the project (a change marks the project as changed); an AutoMap run doesn't save it to a project it builds in place, and a Stationery doesn't carry it.
  - When Designer opens a project that has format overrides and follows, and the pack it follows is another pack of the same Base Format Version than the recorded one, it names both and offers to pin. An offer to pin proposes the recorded pack when it is installed, otherwise the newest. The offer returns at each open until the project is pinned, or generated with the pack it follows and saved. Never edit `GeneratedFormatVersion` by hand to stop it.
  - Generating such a project (format overrides, follows, recorded pack is another pack of the same Base Format Version) logs a warning in every application, and the build goes on: `The project contains overrides to format files, and follows the newest installed format pack of <Base Format Version>. It was last generated with format pack <recorded> and is now generated with format pack <followed>. ...` An AutoMap run doesn't save the record, so the warning returns on every run until the project is pinned, or generated and saved in Designer or Express. A project with no record gets no warning.
  - Before any of these changes `FormatVersion`, Designer's **Override Check** lists the project's overrides whose format file is changed, removed, or added between the two sets of formats. The formats moved from are the recorded ones when they are on the computer, otherwise those of the current `FormatVersion`. **View Differences** compares the old and new format file (not the override); **Cancel** keeps `FormatVersion`. It appears only when the move affects an override and both sets of formats are on the computer, and it leaves out an override of a file that a `.base` snapshot holds. It merges nothing: use the customization-audit skill for that.
  - Pin a project that has format overrides, so that installing a newer pack doesn't change the files its overrides were copied from.

Copy override sources from the library the project actually builds with: the current installation for `{Current}`, the installed pack's `Formats\` folder when the project builds with a pack from the Format Packs folder (2027.1+), otherwise the installation named by `FormatVersion`. `scripts/parse-targets.py --version <project>` prints `FormatVersion`, or `RuntimeVersion` when it is `{Current}`. A file copied from a different version may reference templates, parameters, or SCSS variables that don't exist in the library the project builds with.

## Page Template Assets (`wwpage:attribute-src`)

In a page template (`Pages\*.asp`), an element can have the template copy a file into the output and rewrite its `src` (implemented in `Shared\common\pages\pagetemplate.xsl`):

```html
<img src="images/logo.png" wwpage:attribute-src="copy-relative-to-output-root" />
<script src="scripts/custom.js" wwpage:attribute-src="copy-relative-to-output-root-with-generation-hash"></script>
```

- The `src` path is relative to the template's own directory, so put the asset beside the overriding template, e.g. `Formats\WebWorks Reverb 2.0\Pages\images\logo.png` next to `Pages\Header.asp`.
- `copy-relative-to-output-root` copies the file once and writes a path relative to the output root.
- `copy-relative-to-output-root-with-generation-hash` does the same and appends `?v=<generation hash>` for cache-busting. The shipped Reverb 2.0 `Connect.asp`, `Page.asp`, and `Splash.asp` use it for scripts and stylesheets.
- Values such as `header-logo-src` and `company-logo-src` are not file copies. They name `wwpage:Replacement` values filled from target settings (Header Logo, Company Logo), and `wwsetting:<setting-name>` reads a setting directly. Leave them in place when the asset should stay configurable per target.
- Don't put template assets in `Files\`. That folder is copied into the output per group, so relative paths from chrome pages break.

When restructuring a Reverb template, keep the existing `ww_skin_*` wrapper elements (for example `ww_skin_header_logo_container` in `Header.asp`) and wrap new elements around them. `skin.scss` styles those classes, and dropping one silently loses its styling. SCSS customization is covered in the reverb2 skill (`references/scss-architecture.md`, `workflows/scss-theming.md`).
