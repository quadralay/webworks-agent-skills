# Product Foundations

Platform facts every ePublisher skill assumes.

## Platform

- Designer, Express, and AutoMap run only on Windows. The engine and adapters are .NET.
- Format transforms run in .NET `XslCompiledTransform`: **XSLT 1.0 only**. ePublisher-specific extension functions (`wwprojext:`, `wwlog:`, …) are documented at `https://static.webworks.com/docs/epublisher/latest/help/#/xslt-extensions`. To fetch a `#/<id>` page without a JavaScript runtime, use the reverb2 skill's `workflows/landmark-resolution.md`.
- The exception is DITA preprocessing, which runs DITA Open Toolkit (XSLT 2.0 capable) from `Adapters\xml\scripts\dita\`. The XML adapter's `dita-ot-version` setting picks the toolkit version (default 4.4; templates `Adapters\xml\scripts\dita\ant\webworks-<version>.xml`).
- `.wez` files are zip archives used by the installer. Work with the extracted `Formats\<FormatName>\` folder instead.

## Installation Layout (`<VersionRoot>`, e.g. `C:\Program Files\WebWorks\ePublisher\2026.1`)

- `Formats\<FormatName>\`: one folder per output format, each with a `format.wwfmt` (`publish-pipeline-guide.md`). `Formats\Shared\` holds the transforms and resources shared by all formats; it is not a format.
- `Adapters\`: the input adapters `xml\` (XML and DITA), `Word\`, `FrameMaker\`, and `helper\` (`helper\markdown\` = Markdown++). An adapter with project-level settings has an `adapter.fti` (`xml`, `Word`, `FrameMaker`). Those settings are saved in the project's `<AdapterConfigurations>`.
- `Helpers\`: bundled tools used by the product, including a Python. Don't run skill scripts with that Python (see SKILL.md § Scripts).

Output formats shipped in 2026.1: Dynamic HTML, eBook - ePUB 2.0, Eclipse Help, Markdown++, Microsoft HTML Help 1.x, Oracle Help, PDF, PDF - XSL-FO, Sun JavaHelp 2.0, WebWorks Help 5.0, WebWorks Reverb, WebWorks Reverb 2.0.

## Generated-Output Strings

Text that ePublisher writes into output ("Table of Contents", "Search", …) lives in `Formats\Shared\common\locale\locales.xml`. A `Transforms\locales.xml` in the format folder (`Formats\<FormatName>\Transforms\locales.xml`, at project or installation level) overrides or extends it, and `uilocales.xml` follows the same pattern. These are separate from the application's `.resx` UI strings.

## Debugging Entry Points

- Build log: `<project>\Logs\<TargetName>\generate.log`. `wwlog:Message(…)` in an `.xsl` writes to it.
- Intermediate files: the Data directory (`wif-guide.md`). Its `files.info` maps every file to the stage that produced it (`publish-pipeline-guide.md`).
- To verify a format or adapter change, copy a known-good build to `Output.golden`, rebuild after the change, and diff `Output` against it. For diff-friendly Reverb settings, see `format-traits-guide.md` § Recipe.

## Terminology

Use the product's words: *targets* (output targets) not "configurations", *Stationery* not "templates", *groups* not "collections". WebWorks writing convention: user-facing text (help topics, deliverables, UI or log wording) uses the user register, while internal docs may use the developer term:

| Developer register | User register |
|---|---|
| deploy target, deployment target | deploy destination |
| mirror | shared destination; "the deployed output at the destination" |
| descriptor, composition descriptor | deployed record |
| harvest | "read the deployed output" |
| orchestration (job model) | composition |
| Mimic | launcher |
| `platform` action, Platform deploy setting | WebWorks Platform destination |
| token, token store | connection, saved connection (`WEBWORKS_PLATFORM_TOKEN` keeps its name) |

On the WebWorks Platform, an *Output* is the hosted copy of one output target's output; never call it an output target.

Canonical glossaries: the ePublisher repository's `docs/reference/glossary.md`, and `quadralay/markdown-plus-plus` `GLOSSARY.md` for Markdown++ terms (a *comment tag* contains *commands*; combine commands with `;` in one tag, never stack tags).

## Sources, in Order

1. This plugin's skill references
2. `https://static.webworks.com/docs/epublisher/latest/help/`
3. The installed format files (`.wwfmt`, `.xsl`, `.fti`, `.asp`) and adapter files

ePublisher, AutoMap, Reverb, and Markdown++ are proprietary. Don't fill gaps from general knowledge; read the files or ask the user.

## Support

Help menu → `https://www.webworks.com/support`. A support case needs the customer's Contract ID (a GUID), which is shown in **Help > License Keys...**.
