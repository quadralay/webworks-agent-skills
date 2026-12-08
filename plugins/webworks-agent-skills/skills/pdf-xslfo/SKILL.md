---
name: pdf-xslfo
description: >
  AUTHORITATIVE REFERENCE for the WebWorks ePublisher "PDF - XSL-FO" output
  format. Use this skill WHENEVER working with a PDF - XSL-FO target. This
  includes: (1) debugging a failed or wrong PDF build — including a PDF
  missing while the build reports success, (2) reading Apache FOP
  errors/warnings in generate.log or reproducing a compile against the
  stitched .fo intermediate, (3) image scaling/quality in PDF output,
  (4) table behavior across page breaks (repeating captions, headers),
  (5) links between per-document or per-group PDFs, (6) customizing page
  layout via Pages/*.asp templates or overriding Transforms/*.xsl
  (content.xsl, compile.xsl), (7) auditing PDF - XSL-FO overrides on
  upgrade. ALWAYS consult this skill before editing PDF - XSL-FO overrides.
  Distinct from the legacy "PDF" print-driver format — check the target's
  format name first. Triggers: PDF build failed, PDF missing, FOP error,
  blurry image in PDF, table caption, links between PDFs, customize PDF
  footer, .fo file, XSL-FO.
---

# pdf-xslfo

The ePublisher layer (page templates, pipeline, settings, FOP invocation) is proprietary: use this skill and the format source (`Formats/PDF - XSL-FO/`), not training data. Standard `fo:` semantics apply, but Apache FOP implements only a subset of XSL-FO, so check a feature against the bundled FOP version before building a fix on it.

## Version in Use

Do this before answering. This skill serves every ePublisher version from 2024.1 on, and marks what only some of them have.

1. Find the installed build and the project's Base Format Version (epublisher skill, `references/version-compatibility.md` § Find the Version in Use).
2. Ignore content marked newer than that version: `(2026.1+)` needs that version, `(2026.1.4788+)` needs that build, and `(through 2025.1)` stopped being true after it. Content with no marker is true for every version. When the user asks for something their version lacks, say which version or build it needs.

## Format Identity

Confirm the target's `<Format Name="...">` in the project file first:

| Format name | Engine | Results |
|-------------|--------|---------|
| `PDF - XSL-FO` | XSL-FO compiled by Apache FOP (Java) | Document, group, project; this skill |
| `PDF` | Legacy print-driver pipeline (no FO, no FOP) | Document, group; NOT covered here |

## Pipeline

Format source: `format.wwfmt`, `Pages/` (`Page.asp` skeleton plus `Title.asp`, `TOC.asp`, `Body.asp`, `Index.asp`), `Transforms/`. After the common pipelines, these run for each enabled result mode:

| Pipeline | Transforms | Does |
|----------|------------|------|
| `Flows` | `flows-*.xsl` | Enumerates and names flows; preprocesses `Page.asp` into the assembly skeleton |
| `Page` | `pages.xsl` (includes `content.xsl`) | Renders each content split to an `.fo` fragment |
| `Stitch` | `stitch-{document,group,project}.xsl` (include `stitch.xsl`) | Assembles title, TOC, body, and index into one `.fo` per result |
| `Compile` | `compile-{document,group,project}.xsl` (include `compile.xsl`) | Runs Apache FOP on each stitched `.fo` |
| `PDFLinks` (2026.1.4788+) | `links.xsl` | Writes per-document and per-group PDFs to Output with cross-PDF links restored |

On 2026.1.4788+, the project PDF compiles straight to Output; per-document and per-group PDFs compile into the Data directory and `PDFLinks` deploys them. Document results in a project with more than one document, and group results in a project with more than one group, get a `fox:destination` named destination per element ID from `Stitch`, about 300 bytes per paragraph (EPUB3087).

## Result Settings

Result Options group of the target's format settings:

| Setting | UI label | Default |
|---------|----------|---------|
| `generate-per-document-result` | Generate per Document result | `false` |
| `generate-group-result` | Generate per Group result | `true` |
| `generate-project-result` | Generate Project result | `false` |
| `pdf-links-between-files` (2026.1.4788+) | Links between PDF files open in | `web-browser` |

`pdf-links-between-files` applies only to links between per-document PDFs and between per-group PDFs (EPUB3088):

- `web-browser` (**Web browsers**): `content.xsl` writes a `.pd_#nameddest=` placeholder, which FOP emits as a URI action, and `links.xsl` rewrites it to `.pdf#nameddest=` (same length, so no PDF offset moves). Chrome and Edge open the linked location; Acrobat opens the other PDF at its first page.
- `acrobat` (**Adobe Acrobat**): writes `.pdf#dest=`, which FOP emits as a remote go-to action. Acrobat and Reader open the linked location; browsers do not follow the link.

## Debugging

- **Pivot on the stitched `.fo`** in the target's Data directory (locate it through `files.info`; epublisher skill `references/publish-pipeline-guide.md`). A wrong `.fo` puts the cause upstream (styles, `content.xsl`, source); a correct `.fo` puts it on the FOP side (fonts, xconf, FO feature support). Reproduce with `references/fop-engine.md` § Manual Re-run.
- **PDF missing from Output:**
  1. Check the three `generate-*-result` settings.
  2. Search `Logs/<target>/generate.log` for `[ERROR]`, `SEVERE`, `Exception`; the first hit is the real failure. A FOP failure does not fail the build (through 2025.1, EPUB2926), and one that leaves a partial PDF does not either (through 2026.1.4788, EPUB3113; `references/fop-engine.md` § Reading FOP Output).
  3. 2026.1.4788+: a compiled PDF in Data but not in Output means the `links.xsl` write failed. generate.log has `PDF file could not be written: <path>`, typically because the PDF is open in another program.
- **Links between PDFs:** the links name files that were never written, and open at page 1 (through 2026.1.4787, EPUB3087). On 2026.1.4788+, match the viewer to `pdf-links-between-files`. The warning `Links to other PDF files do not work in <path>` means the xconf encrypts the PDF or compresses its objects, so `links.xsl` found no placeholders to restore.
- **FOP validation error:** usually an override emitting incomplete FO for an edge case (an empty `fo:table-cell` is the classic). Fix the emitting template, never the `.fo`.
- **Blurry raster images, repeating table captions:** `references/solved-cases.md`.
- **Wrong fonts or missing glyphs:** `references/fop-engine.md` § Configuration and Fonts.
- **Customization didn't take:** confirm the override level wins, rebuild fully, then check whether the change reached the stitched `.fo`.

## Customization

File-resolver precedence applies (epublisher skill `references/file-resolver-guide.md`). Use the least powerful mechanism that works:

1. **Format settings and style properties** (Style Designer): no override files; survive upgrades.
2. **Page template override** (`Pages/*.asp`): structural page changes. Keep the `wwpage:*` attributes intact; the engine fills the slots from Page style configuration.
3. **Transform override** (`Transforms/*.xsl`): a whole-file copy that shadows upstream fixes after every upgrade. Annotate each edit with its ticket number, keep the delta minimal, and re-base at upgrade (the customization-audit skill finds the drift). A `compile.xsl` override also pins the FOP version (`references/fop-engine.md`).

XSLT 1.0 only.

## References

- `references/fop-engine.md`: FOP invocation, Java and FOP versions, xconf and fonts, log reading, manual re-run, `compile.xsl` overrides
- `references/solved-cases.md`: raster image scaling (EPUB2923), repeating table captions, guarding against empty FO

## Related Skills

| Skill | Use for |
|-------|---------|
| **epublisher** | Project file, file resolver, format traits, pipeline and Data-directory model |
| **automap** | CLI builds. PDF - XSL-FO cannot be a `.wacj` composition member. A green build can hide a FOP failure (through 2026.1.4788): check that expected PDFs exist (through 2025.1), or check generate.log for FOP `[ERROR]`/`SEVERE` Warnings (2026.1+) |
| **customization-audit** | Drift in `content.xsl` / `compile.xsl` overrides on upgrade |
| **markdown-integration** | Markdown++ sources feeding the target (per-image graphic styles, variables, conditions) |

FOP errors, font configuration, and FO feature support: `xmlgraphics.apache.org/fop/` (match the bundled FOP version).
