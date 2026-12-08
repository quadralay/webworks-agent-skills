---
name: markdown-integration
description: >
  AUTHORITATIVE REFERENCE for how WebWorks ePublisher publishes Markdown++ (.md)
  source documents. Use when wiring .md files into a .wep/.wrp/.wxsp project or
  .waj job: giving $variable; references values, setting condition visibility
  per target, mapping <!--style:--> names to Stationery styles, composing
  documents with <!--include:-->, or getting markers, aliases, front matter,
  Landmark IDs, and CSH topics into Reverb output. Also use to diagnose
  Markdown++ output problems: a literal $name; in output, conditional content
  that won't hide, a style that doesn't render, a link to an included file
  that goes nowhere, or a marker that has no effect. For Markdown++ syntax and
  validation outside ePublisher, use the markdown-plus-plus skill from the
  quadralay/markdown-plus-plus plugin.
---

<objective>

# markdown-integration

What ePublisher's Markdown adapter (`Adapters/helper/markdown/`) does with Markdown++ source, and where each Markdown++ feature gets its values in a project or job. Markdown++ syntax is in the **markdown-plus-plus** skill ([`quadralay/markdown-plus-plus`](https://github.com/quadralay/markdown-plus-plus)). Don't rely on training data here: the adapter and its project settings are proprietary.

Unresolved variables, unset conditions, unknown styles, missing includes, and rejected comment commands all publish without a build error, so check before you build.
</objective>

<version_in_use>

## Version in Use

Do this before answering. This skill serves every ePublisher version from 2024.1 on, and marks what only some of them have.

1. Find the installed build and the project's Base Format Version (epublisher skill, `references/version-compatibility.md` § Find the Version in Use).
2. Ignore content marked newer than that version: `(2026.1+)` needs that version, `(2026.1.4788+)` needs that build, and `(through 2025.1)` stopped being true after it. Content with no marker is true for every version. When the user asks for something their version lacks, say which version or build it needs.

</version_in_use>

<check_before_building>

## Check Before Building

1. Validate syntax with the markdown-plus-plus skill's `validate-mdpp.py`. If that plugin isn't installed, ask the user to install it from `quadralay/markdown-plus-plus`.
2. Audit what each target will leave unresolved:

   ```bash
   python scripts/audit-bindings.py <project.wep|.wrp|.wxsp|job.waj> [--target NAME] [--json]
   ```

   It expands includes the way the adapter does and reports, per target:
   - `literal-variable`: no value for the target, or Use Document Value on
   - `hyphen-variable`: a name with `-`, not substituted (through 2026.1)
   - `indented-variable`: on list content indented four or more spaces, such as a list item's continuation paragraph, not substituted (through 2026.1)
   - `unset-condition`: no visibility for the target, or Use document value on
   - `include-only-link`: a link to a file that comes in only by include

   Exit 0 means no findings, 1 means findings (or an unknown `--target`), and 2 means the file is missing or isn't valid XML. Not every finding is a mistake: a document may show `$name;` on purpose.

</check_before_building>

<diagnose>

## Symptom, Cause, Fix

- **Output shows the literal `$name;`.** The target passes no value: the variable is missing from the target's `<Variables>`, or its `UseDocumentValue` is `True`, the default for a scanned variable. Set a value in **Target > Variables**, which clears Use Document Value, or write `UseDocumentValue="False"` in the XML. Other causes: the adapter reads the line as an indented code block (see `references/integration-patterns.md`), or (through 2026.1) the name has a `-` (rename it with `_`) or the line is indented four or more spaces, as in a list item's continuation paragraph.
- **Conditional content won't hide.** The condition is unset for the target: it's missing, left at **Use document value**, or spelled with different case. Unset conditions publish content for both the name and its negation. Set **Visible** or **Hidden** in **Target > Conditions**. The target's Boolean expression settings don't apply to Markdown++.
- **A style doesn't render.** The Stationery has no rule for the exact name, including case, so the element keeps the adapter's defaults. Define the style in Style Designer, or style the element's class in Reverb CSS. A blank line between the tag and its element also detaches the tag (markdown-plus-plus attachment rule).
- **A link to an included file renders as plain text, or opens raw Markdown from `baggage/`.** Link to the host document with the alias instead.
- **A marker has no effect.** Its marker style is missing or its **Marker type** is Ignore, the key appears twice in one tag (only the last value is kept), or the adapter rejected the command (search the built HTML for raw `<!-- marker:` text).
- **Content appears twice.** A file is a group document and is also included by another one. Keep only the host in the group.
- **A Landmark ID or `#/` URL changed after a file moved.** The paragraph style uses a hashed **Landmark ID Format**. Switch it to **Source ID** and give the heading an alias.

</diagnose>

<references>

## Reference

`references/integration-patterns.md` covers:

- The processing order: per file, front matter, conditions, link rebasing, and includes, then variables on the assembled text
- Variables and conditions: the project and job XML, Use Document Value, and evaluation rules
- Default style names, Stationery rule matching, and Reverb class names
- Includes, document groups, and linking to included content
- Marker values, names, IndexMarker levels, and inline, list, and blockquote markers
- YAML front matter becoming markers
- Aliases, Landmark IDs, and CSH topics

</references>

<related_skills>

## Related Skills

| Skill | Use for |
|-------|---------|
| **markdown-plus-plus** ([`quadralay/markdown-plus-plus`](https://github.com/quadralay/markdown-plus-plus)) | Syntax, the attachment rule, validation (`validate-mdpp.py`), bulk heading aliases (`add-aliases.py`) |
| **epublisher** | Project file structure, targets (`parse-targets.py`), the file resolver |
| **automap** | Job file `<Conditions>` and `<Variables>` overrides, and builds |
| **reverb2** | Reverb CSS/SCSS for styles, `url_maps.xml` (`parse-url-maps.py`), browser tests |

</related_skills>
