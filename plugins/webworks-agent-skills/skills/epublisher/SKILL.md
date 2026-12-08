---
name: epublisher
description: >
  AUTHORITATIVE REFERENCE for WebWorks ePublisher projects. Use when reading or
  editing .wep/.wrp/.wxsp project XML (targets, groups and documents, Merge
  Settings, Origin and Stationery synchronization), deciding where a format
  override file goes (Targets/Formats/.base/installation resolver order),
  translating a setting's UI label to its internal trait name or writing
  FormatSettings/Options/Properties, tracing format.wwfmt pipelines, or
  inspecting WIF and the Data directory.
---

# epublisher

ePublisher is proprietary. Use this skill's references and the installed format files, not general knowledge. It runs on Windows only, and its format transforms are **XSLT 1.0**. Project files, `.fti` files, and XSL use internal names that differ from the UI labels (`references/FormatTraitInfoStrings.resx` maps them).

A question about something the project lacks ("show me the PDF target") is a query: report what exists. Don't add targets, groups, documents, or override files unless the user asks for them.

## Version in Use

Do this before answering. This skill serves every ePublisher version from 2024.1 on, and marks what only some of them have.

1. Find the installed build and the project's Base Format Version (`references/version-compatibility.md` § Find the Version in Use).
2. Ignore content marked newer than that version: `(2026.1+)` needs that version, `(2026.1.4788+)` needs that build, and `(through 2025.1)` stopped being true after it. Content with no marker is true for every version. When the user asks for something their version lacks, say which version or build it needs.

## References

| Read | When |
|------|------|
| `references/project-parsing-guide.md` | Project XML: root and child order, `<Format>` targets, `<Groups>`/documents/books, IDs, paths, `IdentityPath`, Merge Settings, `<Origin>` and synchronization, Save as Express Project |
| `references/file-resolver-guide.md` | Where an override goes and which copy wins: resolver order for `wwformat:`/`wwtransform:`, `.base` snapshots, `FormatVersion`, page-template assets (`wwpage:attribute-src`) |
| `references/format-traits-guide.md` | Settings, Options, Properties: `.fti` definitions, `<FormatSettings>`, `<Rules>`/`{WWDefaultRule}`, global vs. per-target rules, value lookup, XSL access, diffable-output recipe |
| `references/FormatTraitInfoStrings.resx` | UI label → internal trait name (search the `<value>` text) |
| `references/publish-pipeline-guide.md` | `format.wwfmt` structure, pipeline order, intermediate file naming, `files.info` |
| `references/wif-guide.md` | Data directory location and layout, WIF structure |
| `references/product-foundations.md` | Installation layout, shipped formats, XSLT/DITA constraints, output locale strings, log location, terminology registers |
| `references/version-compatibility.md` | Finding the version in use, reading the version markers, and the index of versions and builds |

Related skills: **automap** (builds, job files, deploy), **reverb2** (Reverb 2.0 output, SCSS, testing), **pdf-xslfo** (PDF - XSL-FO), **markdown-integration** (Markdown++ sources in a project: per-target variables and conditions, style mapping to Stationery, adapter behavior), **customization-audit** (reviewing overrides on upgrade).

## Scripts

The scripts need Python 3.10+ (on Windows: `py -3 scripts/<tool>.py`). Don't use the Python in an ePublisher installation's `Helpers\` folder; it's for the product, has no pip, and older releases bundle a version below 3.10.

- **`scripts/parse-targets.py <project>`**: list target names. Flags: `--list` (details), `--format-names`, `--json` (names, IDs, formats, output dirs), `--version` (format version for override sources), `--validate "<TargetName>"`. Exit codes: 0 ok, 1 file missing/invalid, 2 bad args, 3 no targets.
- **`bash scripts/manage-sources.sh --list|--validate <project>`**: list documents/books with inclusion, or check that source paths exist. `--add <path> --group <name>`, `--remove <path>`, and `--toggle <path>` print the exact edit to make (with a new `DocumentID` for `--add`) and don't modify the file. Exit codes: 0 ok, 1 project invalid, 2 bad args, 3 no documents, 4 source missing.
- **`scripts/copy-customization.py --source <install file> --destination <project file>`**: copy an installation file into an override folder, checking the parallel path. See `references/file-resolver-guide.md`.
- **`scripts/resolve-version-root.py [--project-file <p>] [--version <v>] [--path-only]`**: find the installation's `VersionRoot` (`Formats\`, `Adapters\`, `Helpers\`).

`templates/project.wep` is a minimal valid project to start from.
