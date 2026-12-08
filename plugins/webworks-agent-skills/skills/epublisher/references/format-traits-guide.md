# Format Traits

How to find, read, write, and use format traits: target Settings, and per-style Options and Properties.

| Kind | Scope | Defined in `.fti` | Stored in project as | Read in XSL with |
|------|-------|-------------------|----------------------|------------------|
| Setting | Whole target | `<Setting>` | `<FormatSetting>` in `<FormatSettings>` | `wwprojext:GetFormatSetting()` |
| Option | One style rule | `<Option>` in `<RuleTraits>` | `<Option>` in a `<Rule>` | `wwprojext:GetContextRule()` → `wwproject:Options/wwproject:Option` |
| Property | One style rule (CSS-like) | `<Property>` in `<RuleTraits>` | `<Property>` in a `<Rule>` | `wwprojext:GetContextRule()` → `wwproject:Properties/wwproject:Property` |

## Internal Names vs. UI Labels

Project files, `.fti` files, and XSL use internal names (`connect-browser-tab-title`). The UI shows labels ("Browser Tab Title"). `FormatTraitInfoStrings.resx` in this directory maps them: `<data name="<internal-name>"><value>UI label</value></data>`. To translate a label a user gives you, search the `<value>` text and take the `name`. It covers Settings and Options, and most Properties. Properties appear in the UI as labeled fields in panels (e.g. `text-indent` is **Indent** in the Text panel's **Flow** box) and use CSS property names (`font-size`, `margin-left`, `color`).

The `.resx` copy is synced from the product source (`Publish/Core/Resources/FormatTraitInfoStrings.resx`) at each release.

## Definitions: `.fti` Files

When a pipeline stage runs `foo.xsl`, the engine loads `foo.fti` from the same folder if it exists, always plus `Shared\common\classes.fti`. So a trait's definition sits next to the transform that uses it, resolved through the same override hierarchy (`file-resolver-guide.md`).

```xml
<FormatTraitInfo version="1.0" xmlns="urn:WebWorks-Engine-FormatTraitInfo-Schema">
  <Classes>…</Classes>
  <Groups>…</Groups>
  <Settings>
    <Setting name="connect-browser-tab-title" group="reverb-2.0" default="page-title">
      <SettingClass name="string" />
    </Setting>
  </Settings>
  <RuleTraitsSet>
    <RuleTraits category="Paragraph">
      <Options>
        <Option name="use-numbering" group="options" default="true">
          <OptionClass name="boolean" />
        </Option>
      </Options>
      <Properties>…</Properties>
    </RuleTraits>
  </RuleTraitsSet>
</FormatTraitInfo>
```

- `<RuleTraits category>` is `Paragraph`, `Character`, `Table`, `Page`, or `Graphic`.
- An Option or Setting with several `<OptionClass>`/`<SettingClass>` children accepts any of those classes. For example, `split-priority` on Paragraph accepts `use-toc-level` (default), `none`, or a number.
- To find a trait's default, kind, and category, grep the format's `.fti` files: `grep -rn 'name="split-priority"' --include=*.fti "<VersionRoot>/Formats"`.

## Settings in the Project File

```xml
<FormatConfigurations>
  <FormatConfiguration TargetID="Lf3DjZlhl_A" ChangeID="">
    <FormatSettings>
      <FormatSetting Name="file-processing-pretty-print" Value="true" />
      <FormatSetting Name="connect-browser-tab-title" Value="My Help System" />
    </FormatSettings>
  </FormatConfiguration>
</FormatConfigurations>
```

- Only `<FormatSetting>` elements inside `<FormatSettings>` are read. A bare `<FormatSetting>` directly under `<FormatConfiguration>` is silently ignored.
- `TargetID` must match a `<Format TargetID>` (find it with `python scripts/parse-targets.py --json <project>`). A `<FormatConfiguration>` with an unknown `TargetID` is ignored.
- `<FormatConfiguration>` children, in write order: `<Rules>` (per category), `<Conditions>`, `<Variables>`, `<XRefFormats>`, `<FormatSettings>`, `<NodeConfigurations>`, `<DocumentConfigurations>`, `<MergeSettings>` (see `project-parsing-guide.md`).

## Options and Properties in the Project File

```xml
<GlobalConfiguration ChangeID="">
  <Rules Type="Paragraph" Default="{WWDefaultRule}" ChangeID="">
    <Rule Key="{WWDefaultRule}">
      <Options>
        <Option Name="split-priority" Value="none" Source="Explicit" />
      </Options>
    </Rule>
    <Rule Key="Heading 1">
      <Options>
        <Option Name="toc-level" Value="1" Source="Explicit" />
      </Options>
      <Properties>
        <Property Name="font-size" Value="18pt" Source="Explicit" />
      </Properties>
    </Rule>
  </Rules>
</GlobalConfiguration>
```

- `<Rules Type>` is `Paragraph`, `Character`, `Marker`, `Graphic`, `Table`, or `Page`. Any other value is silently ignored.
- `<Rule Key>` is the style name. `{WWDefaultRule}` (braces included) is the prototype rule, shown as **[Prototype]** in Style Designer, and every style in the category inherits from it. `Default="{WWDefaultRule}"` names it; ePublisher writes it on every `<Rules>` block. A `<Rule>` may also have `ParentRule`, which names the style it inherits from.
- `Source` values: `Explicit` (set by the user), `Inherit`, `Paragraph`, `Catalog`, `DoNotEmit`, `None`. **Every `<Option>` needs `Source`**: without it the load fails with "The specified file is not a valid ePublisher project." Write `Source="Explicit"` on every hand-authored Option and Property.

### Global vs. per-target rules

- `<GlobalConfiguration>` rules apply to every target.
- `<Rules>` inside `<FormatConfiguration TargetID>` override them for one target (Style Designer's **Target Properties** / **Target Options** tabs).
- **A per-target rule must also exist in `<GlobalConfiguration>`.** The build registers rules from `<GlobalConfiguration>` only and then looks up per-target overrides by name. A rule that exists only per-target is never used, and `GetContextRule` silently returns the default rule. An empty `<Rule Key="ScaledImage" />` in the global `<Rules>` is enough.

**Value lookup** for an Option or Property on a style:

1. Explicit value on the style's per-target rule
2. Explicit value on its global rule
3. Each `ParentRule` up the chain (per-target first at each step)
4. The `{WWDefaultRule}` prototype (per-target first)
5. For Options, the `.fti` `default`

`Inherit` values are skipped at every step. As a result, an explicit value on a named style beats the prototype. To force a value for a whole category, set it on `{WWDefaultRule}` **and** on every rule in that `<Rules>` block that already declares the same trait. Keep the prototype row so that styles not yet listed pick up the value too.

Style Designer (2026.1+) supports multi-select (Ctrl/Shift-click) for one edit across several styles. A blank cell means the selected styles differ. `[Prototype]` is excluded from a multiple selection, so set it separately. Each style is edited one at a time (through 2025.1).

## Reading Traits in XSL

```xml
<xsl:variable name="VarTitle" select="wwprojext:GetFormatSetting('connect-browser-tab-title', 'Help')" />

<xsl:variable name="VarRule"
  select="wwprojext:GetContextRule('Paragraph', $ParamParagraph/@stylename, $ParamSplit/@documentID, $ParamParagraph/@id)" />
<xsl:variable name="VarGenerate"
  select="$VarRule/wwproject:Options/wwproject:Option[@Name = 'generate-output']/@Value" />
<xsl:variable name="VarSep"
  select="$VarRule/wwproject:Properties/wwproject:Property[@Name = 'breadcrumbs-separator']/@Value" />
```

- `GetFormatSetting(name)` or `GetFormatSetting(name, default)`.
- `GetContextRule(ruleType, styleName, documentID, elementID)` returns the resolved rule. `elementID` is the WIF element's `@id`. `GetOverrideRule` takes the same arguments.
- Reverb transforms also define `<xsl:key name="wwproject-property-by-name" match="wwproject:Property" use="@Name"/>`.
- Full extension reference: `https://static.webworks.com/docs/epublisher/latest/help/#/xslt-extensions` (resolve `#/` links with the reverb2 skill's `workflows/landmark-resolution.md`).

## Recipe: Diffable / Golden-Test Reverb Output

For output compared by diff (golden tests, regression checks, migration reviews):

```xml
<!-- in the target's <FormatConfiguration> -->
<FormatSettings>
  <FormatSetting Name="file-processing-pretty-print" Value="true" />  <!-- "Pretty Print": indented HTML -->
  <FormatSetting Name="show-first-document" Value="true" />           <!-- "Use first document as splash page": deterministic entry page -->
</FormatSettings>
```

```xml
<!-- in <GlobalConfiguration>: one HTML file per source document -->
<Rules Type="Paragraph" Default="{WWDefaultRule}" ChangeID="">
  <Rule Key="{WWDefaultRule}">
    <Options><Option Name="split-priority" Value="none" Source="Explicit" /></Options>
  </Rule>
  <!-- repeat the same Option on every Paragraph rule that already declares split-priority -->
</Rules>
```

`split-priority` is labeled "Page break priority" in the UI.
