# Markdown++ in ePublisher: Adapter Reference

How ePublisher's Markdown adapter (`Adapters/helper/markdown/` in the installation) turns Markdown++ source into a published document. Format syntax is in the `markdown-plus-plus` skill ([`quadralay/markdown-plus-plus`](https://github.com/quadralay/markdown-plus-plus)); this file covers what ePublisher does with it.

## Processing Order

For each source document in a build, the adapter:

1. Processes the host file and then each included file, recursively. For each file, it removes a BOM, turns YAML front matter into a `markers:{...}` comment tag, removes the content of conditions that evaluate false, rebases relative link and image paths to that file's folder, and replaces each `<!--include:...-->` line with the included file's processed text.
2. Substitutes variables in the assembled text.
3. Parses the result into WIF (styles, aliases, markers).

Consequences:

- A condition can wrap an include. The included file is read only when the condition is true.
- Variable values are inserted as Markdown source before parsing, so a value can carry Markdown (`**bold**`). A value can't add an include or a condition, because those are already resolved.
- Front matter in an included file becomes markers on that file's first element inside the host.

The adapter's warnings appear in the build log as warnings; none of them fails the build. When ePublisher scans documents (Designer's **Scan Selected**), the adapter runs the same include expansion and reports the documents' styles, marker names, conditions, and variables to the project. ePublisher records included files as dependencies of the host, so editing an included file rebuilds the host.

The adapter has no project settings of its own: there is no Markdown entry under `<AdapterConfigurations>`.

## Variables

Values are per target: **Target > Variables** in Designer, stored in the project (`.wep`, `.wrp`) or Stationery (`.wxsp`) as:

```xml
<FormatConfiguration TargetID="...">
  <Variables>
    <Variable Name="product_name" Value="ePublisher" UseDocumentValue="False" />
  </Variables>
</FormatConfiguration>
```

An AutoMap job's `<Target>` can replace listed variables for that build; see the `automap` skill's `references/job-file-guide.md` (§ Overrides). In a job, an omitted `UseDocumentValue` reads as `False`.

- **Only `UseDocumentValue="False"` entries reach the adapter.** A scanned variable is added with **Use Document Value** on and an empty value; typing a value in the Variables window turns it off. When you edit project XML, set `UseDocumentValue="False"` yourself.
- **A variable that doesn't reach the adapter** is published as the literal `$name;`. One that reaches it with an empty value is removed.
- **Names with a hyphen** are substituted and listed by the scan (new in 2027.1, pre-release): the adapter matches `$`, a letter, digit, or `_`, then any of those or `-`, then `;`. In 2026.1 and earlier it allows no `-`, so `$product-name;` is neither substituted nor listed, although the Markdown++ name rule allows `-`. Use `_` for projects built with those versions.
- **Not substituted:** text in code fences and one-line code spans, `\$name;` (published as `$name;`), and indented code blocks.
  - An indented code block is a line indented four or more columns past the column where its list item's text starts, or past the margin outside a list. A list item's continuation paragraph (`1. Step`, a blank line, then `    More text $name;`) is substituted, and a tab-indented code block is skipped (both new in 2027.1, pre-release).
  - In 2026.1 and earlier, every line indented four or more spaces is skipped, list continuations included, and tab-indented lines are substituted.
  - Known mismatches with the Markdown parser, all versions: `>     $name;` (indented code inside a blockquote) is substituted, and a top-level line indented four or more spaces is skipped even when it continues a paragraph or starts a bullet.
- Names are case-sensitive.

## Conditions

Visibility is per target: **Target > Conditions** in Designer, stored as:

```xml
<Conditions Expression="" UseClassicConditions="False" UseDocumentExpression="True">
  <Condition Name="print_only" Value="Hidden" Passthrough="False" UseDocumentValue="False" />
</Conditions>
```

A job's `<Condition name="..." value="True|False">` replaces a listed condition for that build (`automap` skill, `references/job-file-guide.md`).

- **Only `UseDocumentValue="False"` entries reach the adapter.** A condition that doesn't reach it is unset. That covers a condition the project hasn't scanned and a scanned condition left at **Use document value**, the default. Content for an unset condition is always published, under both `<!--condition:x-->` and `<!--condition:!x-->`.
- **Evaluation:** `Visible` is true and `Hidden` is false. A comma is OR, a space is AND, and a leading `!` is NOT. Names must match exactly, including case: `Web` in a document is unset when the target defines `web`.
- **Ignored for Markdown++:** the target's Boolean expression settings (`Expression`, `UseClassicConditions`, `UseDocumentExpression`) and `Passthrough`.
- Conditions are resolved at build time. Content that evaluates false isn't in the output at all.

## Styles

With no style tag, the adapter names elements `Paragraph`, `Heading 1` through `Heading 6`, `Title 1` and `Title 2` (setext `=` and `-`), `Blockquote`, `OList`, `UList`, `Code Block`, `Code Fence`, `Table`, `Horizontal Rule`, `Link`, `Image`, and `HTML`. A `<!--style:Name-->` tag replaces the name.

- The scan adds every name to the project's styles. A name with no Stationery rule gets the adapter's defaults for its element kind (a styled blockquote gets the blockquote's grey background and left border) and publishes without warning.
- Stationery rules match the style name exactly, including case (`<Rule Key="WarningCallout">` under `<Rules Type="Paragraph">`). To change how a style renders, edit the Stationery or project in Style Designer, not the `.md` file.
- Reverb writes the style name as the element's `class`, in NCName-safe form (`wwstring:CSSClassName`). Check the class in the built HTML before you write CSS for it; Reverb SCSS customization is in the `reverb2` skill.

## Includes and Document Groups

- An include path is relative to the including file, or absolute. Only `.md` files are included. When a file is missing, isn't `.md`, or is already in the include chain, the adapter logs `Include file not found`, `Include file type not supported`, or `Skipping recursive include file` and leaves the include line in place.
- Add only the host file to a group; its includes come with it. A file that is also a group document is published twice: as its own page and inside the host.
- Relative links and images in an included file resolve from that file's folder.

### Linking to Content That Comes In by Include

An included file is not a project document; only the host is. A link that names the included file has nothing to resolve to, and it fails silently:

- By default, Reverb 2.0 renders the link text with no link.
- With **Preserve Unknown File Links** (`preserve-unknown-file-links`) on, the build copies the `.md` file into `baggage/` and links to the copy, so the reader opens raw Markdown.

Link through the host instead:

| Link from | Write | Example |
|-----------|-------|---------|
| Another project document | The host file, with the target's alias | `[Landmark IDs](../reverb/_reverb.md#landmark-stability)` |
| A file in the same host's include tree | The alias alone | `[Landmark IDs](#landmark-stability)` |
| Another federated parcel, or anywhere paths are unreliable | A Landmark URL (see below) | `[Landmark IDs](#/landmark-stability)` |

`scripts/audit-bindings.py` reports these links before a build. After a build, find them with:

```bash
grep -rho 'href="[^"]*baggage/[^"]*\.md[^"]*"' Output/<target>
```

## Markers

What a marker does depends on its marker style's **Marker type** (`marker-type`, default `ignore`). For example, the Keywords and Description types write the page's `<meta>` tags and feed the Reverb search index, and the Topic alias type (`topic`) makes a CSH topic. A marker name with no Stationery rule does nothing.

- **Values.** A simple-form value may be empty (`marker:DropDownEnd=""`) and may contain `=` and `;` inside its quotes (`marker:Hyperlink="https://example.com/page?id=42"`). A value that needs a double quote, `-->`, or a line break must use the `markers:{...}` form with JSON escapes (`\"`, `>` for the `>`, `\n`).
- **Names.** The simple form takes a letter or underscore, then letters, digits, `_`, `-`, or spaces (`marker:Index Entry="setup"`). The JSON form takes any key.
- **One value per name per element.** The adapter keeps an element's markers by name, so a repeated key keeps only its last value, with no build warning. The markdown-plus-plus validator (1.18.0 and later) reports it as MDPP022. Put each value on a different element. In a multiline table, a tag on its own physical row of a cell attaches to that cell's paragraph:

  ```markdown
  <!-- multiline -->
  | Message                                            | Definition              |
  | -------------------------------------------------- | ----------------------- |
  | <!--marker:TopicAlias="tables_without_summaries"--> |                         |
  | Table is missing a table summary.                  | Insert a table summary. |
  |                                                    |                         |
  ```

- **IndexMarker.** Commas separate entries and a colon separates the two levels: `"Authentication, Security:Tokens"` makes `Authentication` and `Security` > `Tokens`. Text after a second colon is dropped, and an entry can't contain a comma.
- **Lists and blockquotes.** A marker in a list's or blockquote's tag lands on the first paragraph inside it. To mark a later paragraph, tag that paragraph.
- **Inline markers.** A `marker:` or `markers:` command right before a bold, italic, strikethrough, or code run, or before a link, attaches to it. The Markdown++ output format writes such markers back inline while the paragraph style's **Markdown++ markers** option (`markdown++-markers`) is on, which is the default.
- **PassThrough.** A comment command the adapter rejects or doesn't recognize becomes a `PassThrough` marker that carries the raw comment, with no build error. To find one, search the built pages for raw `<!-- marker:` or `<!-- style:` text.

## YAML Front Matter

Front matter becomes markers on the file's first content element:

```markdown
---
description: How to install ePublisher on a single computer.
keywords: install, setup, first run
---

# Installing ePublisher
```

The heading gets a `Description` marker and a `Keywords` marker.

- **Placement.** It must start on the first line, between two lines that hold only `---`.
- **Content.** Flat `key: value` lines only; blank lines and `#` lines are ignored. Any other line, such as a nested value or a `- item` list, leaves the front matter in the document unchanged and logs a warning. A bracketed list (`[install, setup]`) is stored as one JSON string, `["install", "setup"]`, so write keywords as plain comma-separated text.
- **Names.** Each key becomes a marker of the same name. `keywords` and `description` become `Keywords` and `Description` in any capitalization. Other keys (`mdpp-version`, `date`) do nothing unless the Stationery has a marker style for them.
- **Existing tag.** When the first element already has a comment tag, the front matter markers join it, and a key the tag also sets keeps the tag's value.

## Aliases, Landmark IDs, and CSH

- `<!--#alias-->` adds an anchor. The adapter also gives each heading an alias made from its text, which changes when the text does, so give every heading that others link to an explicit alias.
- **Landmark IDs** (Reverb 2.0) are generated for paragraphs whose style's **Generate Landmark ID** (`generate-landmark-id`) is true. Its default, Auto, means paragraphs with a TOC level: the Markdown++ headings and titles. The paragraph style option **Landmark ID Format** (`landmark-id-format`) sets the ID:
  - **Hashed (16 char)**, the default, or **Hashed (8 char)**: a hash of the document's path and its first alias. Moving or renaming the `.md` file changes it.
  - **Source ID**: the first alias itself, which survives a move. `#/<alias>` then reaches the heading.
- **CSH.** The topic ID a host application calls comes from a marker whose Marker type is Topic alias (by convention `<!--marker:TopicAlias="topic-id"-->`), not from the alias. Topics are listed in `url_maps.xml`; check them with the `reverb2` skill's `parse-url-maps.py`.
