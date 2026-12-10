# Project File Reference

Element and attribute reference for ePublisher project files (`.wep`, `.wrp`, `.wxsp`). For per-style Options/Properties and `<FormatSettings>` see `format-traits-guide.md`; for override folders see `file-resolver-guide.md`. A minimal valid project is in `templates/project.wep`.

## Root and Child Order

```xml
<?xml version="1.0" encoding="utf-8"?>
<Project Version="1.1.2.0" ProjectID="hMDzxVACF5I" ChangeID="_7WZ93Dslfk"
         RuntimeVersion="2026.1" FormatVersion="{Current}"
         xmlns="urn:WebWorks-Publish-Project">
  <Origin>…</Origin>                 <!-- only in a linked project -->
  <Formats>…</Formats>               <!-- targets -->
  <Groups>…</Groups>                 <!-- source documents -->
  <GlobalConfiguration>…</GlobalConfiguration>
  <FormatConfigurations>…</FormatConfigurations>
  <FileMappings>…</FileMappings>     <!-- optional -->
  <AdapterConfigurations>…</AdapterConfigurations>
  <ProjectSettings />
</Project>
```

- `RuntimeVersion` / `FormatVersion`: see `file-resolver-guide.md` § Format Version.
- `GeneratedFormatVersion` (optional) (2027.1+): the formats the project was last generated with. See `file-resolver-guide.md` § Format Version.
- `IdentityRoot` (optional): see [Identity paths](#identity-paths-automap-staged-projects).
- Save as Stationery (`.wxsp`) omits `ProjectID`, `ChangeID`, `GeneratedFormatVersion`, `IdentityRoot`, `<Origin>`, `<Groups>`, `<ProjectSettings>`, every `<MergeSettings>` and `<DocumentConfigurations>`, and the `ChangeID` on configurations and rules.

### IDs

`ProjectID`, `TargetID`, `GroupID`, and `DocumentID` are 11-character base64url strings (8 random bytes, no padding; characters `A–Z a–z 0–9 - _`). When adding an element by hand, generate a new unique ID in that form. `ChangeID` attributes mark edits. An empty `ChangeID=""` is valid; it is regenerated only when ePublisher edits that object.

## Targets: `<Formats>/<Format>`

```xml
<Formats>
  <Format TargetName="Help Output" Name="WebWorks Reverb 2.0" Type="Application" TargetID="Lf3DjZlhl_A">
    <OutputDirectory>Output\Help Output</OutputDirectory>
  </Format>
</Formats>
```

| Attribute | Meaning |
|-----------|---------|
| `TargetName` | Target name. AutoMap `-t` takes this value (matched case-insensitively). Names the `Targets\<TargetName>\` override folder, `Logs\<TargetName>\`, and the default output folder |
| `Name` | Output format name. Names the `Formats\<Name>\` override folder and the installed format |
| `Type` | Format library: `Application` (installed format), `User`, or `Project` |
| `TargetID` | Links `<FormatConfiguration TargetID>` to this target; names the target's Data directory |
| `DeployKey` | Name of the deploy destination |
| `DeployScope` | 2026.1+: `groups` or `shell`; absent means Everything (see the automap skill's `references/composition-jobs.md`) |

`<OutputDirectory>` is relative to the project file or absolute. An empty value means `Output\<TargetName>\`. Several targets may share one `Name`.

## Source Documents: `<Groups>`

```xml
<Groups>
  <Group Name="User Guide" Type="normal" Included="true" GroupID="QeGxWoyPnS0" ChangeID="">
    <Document Path="Source\intro.md" Type="normal" Included="true" DocumentID="fID4z7dZCjw" ChangeID="" />
    <Group Name="Reference" Type="normal" Included="true" GroupID="pKmeHzi4O3c" ChangeID="">
      <Document Path="..\shared\api.docx" Type="normal" Included="true" DocumentID="a1B2c3D4e5F" ChangeID="" />
    </Group>
    <Book Path="Source\Manual.book" Type="book" Included="true" DocumentID="9CK1vFTe-0A" ChangeID="">
      <Document Path="Source\Chapter1.fm" Type="normal" Included="true" DocumentID="PNwbOCS_JSw" ChangeID="" />
    </Book>
  </Group>
</Groups>
```

- A `<Group>` holds `<Document>`, `<Book>` (FrameMaker book), and nested `<Group>` elements, and a `<Book>` can hold `<Group>` too. A document's output folder follows its group path.
- Group `Type`: `normal`, `book-folder`, `book-group`. Document `Type`: `normal`, `toc`, `index`, `front-matter`, `book`. A missing `Type` means `normal`.
- `Included` is false only when it is exactly `"false"`. Excluded groups and documents aren't built.
- `Path` is relative to the project file or absolute. ePublisher writes backslashes but also accepts forward slashes. Prefer relative paths, including `..\`, and use absolute paths only for another drive or share.

### Identity paths (AutoMap-staged projects)

When AutoMap stages a project for a Stationery-based job (a `.wxsp`, or a `.wep`/`.wrp` with `useAsStationery="True"`), it sets `<Project IdentityRoot>` to the job file's folder and writes `IdentityPath` on each `<Document>`, relative to that root. Landmark IDs (Reverb) hash `IdentityPath` and fall back to `Path`, so the IDs don't depend on the staging folder. Never add either attribute by hand.

## Merge Settings

Each `<FormatConfiguration>` may hold `<MergeSettings>`: the table of contents of the merged help system built from the project's top-level groups (Designer: **Target > Merge Settings**).

```xml
<MergeSettings Title="Product Help">
  <TOC Name="Guides">
    <MergeGroup GroupID="QeGxWoyPnS0" Title="Getting Started" />
    <TOC Name="Administration">
      <MergeGroup GroupID="pKmeHzi4O3c" Context="admin" />
    </TOC>
  </TOC>
  <MergeGroup GroupID="MNhYFGRoDsU" />
</MergeSettings>
```

- `Title`: merged system title; empty means the target name.
- `<TOC Name>`: a container (folder) in the merged TOC. Containers nest and have no content.
- `<MergeGroup GroupID>`: a **top-level** group only, since nested groups can't be placed. `Title` relabels the TOC entry without renaming the group's output folder. `Context` is the group context for context-sensitive help. `Title` and `Context` are written only when non-empty.
- Element order is TOC order.
- To list a nested group on its own, move its documents into a new top-level group. Its output folder then moves from `Parent\Child\` to `Child\`.
- A `.waj` job file uses group names instead (`<TOC name>`, `<Group name title>`); see the automap skill's `references/job-file-guide.md`.

What the format allows comes from its `format.wwfmt` capabilities:

| Format | `merge-hierarchy` | `merge-title` | `merge-context` |
|--------|-------------------|---------------|-----------------|
| WebWorks Reverb 2.0, WebWorks Reverb, WebWorks Help 5.0 | `toc` | true | true |
| Microsoft HTML Help 1.x, Eclipse Help | `toc` | true | false |
| eBook - ePUB 2.0 | `order` | true | true |
| Sun JavaHelp 2.0, PDF - XSL-FO | `order` | true | false |
| Oracle Help | `order` | false | false |
| Dynamic HTML, Markdown++, PDF | `none` | false | false |

`toc` allows containers and ordering, `order` allows ordering only, and `none` allows neither.

## Origin and Synchronization

A project created from a Stationery, or (2026.1+) from another project, records its origin. A design project has no `<Origin>`.

```xml
<Origin>
  <Path Checksum="<40 hex chars>" LastModified="2026-07-14T18:22:31Z">..\Stationery\Corporate.wxsp</Path>
</Origin>
```

- `<Path>` points to the origin (`.wxsp`, `.wep`, or `.wrp`), stored relative to the project file. Absolute paths are accepted, and a root-relative path (`\Stationery\x.wxsp`) uses the project's drive.
- `Checksum` is the SHA-1 of the origin file at the last create/sync.
- `LastModified` is the origin's UTC last-write time at the last create/sync.

**Out of date** when any is true: no origin recorded; origin file missing; origin's last-write time more than 4 hours from `LastModified`; checksum mismatch; the origin's `<origin-name>.manifest` differs from the project's cached `stationery.manifest`. The check runs when a `.wrp` window opens (Express; Designer 2026.1+) and before an AutoMap build. Design-project (`.wep`) windows never run it.

**Synchronizing** (**File > Synchronize with Stationery**; the browse dialog accepts `.wxsp`, `.wep`, `.wrp`) brings over the `Files\`, `Formats\`, `Targets\`, and `Plugins\` folders (driven by the manifest), styles, targets and their configurations (conditions, variables, cross-reference formats), and adapter configurations. For Target Settings it adds settings new in the origin and removes settings the origin no longer has. A setting the linked project has set to a non-empty value keeps its local value (2026.1+). Groups, documents, and Merge Settings are local and never synchronized.

| Origin | `.base` in linked project | Choose when |
|--------|---------------------------|-------------|
| `.wxsp` | Yes | The design is distributed and must build without the origin |
| `.wep`/`.wrp` (2026.1+) | Only if the origin has them | The linked project should track a live design; the origin and a compatible installation must stay reachable |

### Save as Express Project (Designer, 2026.1+)

**File > Save as Express Project...** saves the design project, then creates `<location>\<name>\<name>.wrp` with `<Origin>` pointing at the current `.wep`. It is disabled in Express-project windows. The new project gets the `Files\`, `Formats\`, `Targets\`, and `Plugins\` folders and the design (formats, targets and settings, styles, conditions, variables, cross-reference formats), with a new `ProjectID`.

The checkbox **Include source documents, groups, and Merge Settings** is cleared by default, which leaves the new project with no groups. When it is selected, `GroupID`s are kept (so Merge Settings still resolve), every `DocumentID` is new, and document paths are re-relativized to the new folder. Document-level style overrides are always dropped, and Designer reports it. The linked project synchronizes against the last *saved* state of the `.wep`. Changes never flow back.
