# Publish Pipeline (`format.wwfmt`)

Each output format's `Formats/<FormatName>/format.wwfmt` defines its build: capabilities, UI tasks, and a dependency graph of XSL stages that turn WIF into output. Start here to find which transform produces a given file.

## File Structure

```xml
<Format version="1.0" xmlns="urn:WebWorks-Engine-Format-Schema">
  <Capabilities>
    <Capability name="merge-hierarchy" value="toc" />
  </Capabilities>
  <TaskGroups>
    <TaskGroup name="generate">
      <Task name="Generate">
        <EntryPoint scope="document" type="page:output" category="pages" />
        <EntryPoint scope="project" type="connect:entry" category="merge" />
      </Task>
    </TaskGroup>
    <TaskGroup name="reports" stringid="reports">
      <Task name="Styles Report" stringid="report-styles" pipeline="Report-Styles">…</Task>
    </TaskGroup>
  </TaskGroups>
  <Pipelines>
    <Pipeline name="TOC">
      <Depends pipeline="Locale" />
      <Depends pipeline="Links" />
      <Depends pipeline="Variables" />
      <Stage type="xsl" action="wwtransform:common/toc/document.xsl">
        <Parameter name="ParameterDependsType" value="engine:wif" />
        <Parameter name="ParameterType" value="toc:document" />
      </Stage>
      …
    </Pipeline>
  </Pipelines>
</Format>
```

- **Capabilities**: `family`, `HTML`/`CSS`/`XHTML` versions, `merge-hierarchy`/`merge-title`/`merge-context` (see `project-parsing-guide.md` § Merge Settings). Reverb 2.0 (2026.1+) adds `generate-empty-project` and the `composition-*` capabilities used by federated composition.
- **EntryPoint**: `scope` is `document`, `group`, or `project`. `type` is a stage's `ParameterType`. `category` is the deployment category.
- **Stage `action`**: `wwtransform:` resolves under `Shared\`, `wwformat:` under the format folder, each through the override hierarchy in `file-resolver-guide.md`.

## Execution

The engine orders pipelines depth-first so that every `<Depends>` pipeline runs before its dependents. It then runs pipelines, and the stages inside each one, **one at a time** (no parallelism). A stage reads the files of the type named by `ParameterDependsType` and writes files of type `ParameterType`.

Common stage parameters: `ParameterDependsType` (input type; `engine:wif` = adapter output), `ParameterType` (output type), `ParameterLocaleType`, `ParameterUILocaleType`, `ParameterLinksType`, `ParameterSplitsType`, `ParameterDocumentSplitsType`, `ParameterProjectSplitsType`, `ParameterBehaviorsType`, `ParameterProjectVariablesType`, `ParameterSegmentsType`, `ParameterTOCDataType`, `ParameterPageTemplateURI` (an `.asp` page template), `ParameterCategory`, `ParameterDeploy`, `ParameterUse`.

**Intermediate file names follow the type.** Most transforms write `translate(ParameterType, ':', '_') + '.xml'`, so `toc:document` → `toc_document.xml` and `links:minimal` → `links_minimal.xml`. To find the stage that wrote a Data-directory file, change `_` back to `:` and search `format.wwfmt` for that `ParameterType`. (Exceptions are hardcoded in the transform, e.g. Reverb 2.0 `reverb_header.xml` / `reverb_footer.xml`.)

To trace an output back to its transforms: search `format.wwfmt` for its `ParameterType` (e.g. `page:output`), read the stage's `action`, and follow `ParameterDependsType` upstream. The TOC chain in Reverb 2.0, for example, is `engine:wif` → `toc:document` → `toc:join` → `toc:hierarchy` → `toc:nest` → `toc:collapse` → `toc:resolve`.

## Reverb 2.0 Pipelines (trunk `format.wwfmt`)

`Pipeline: depends`

```
Locale: –            CompanyInfo: –        CSS: –               SASS: –
ThirdPartyScripts: – ImageTypes: –         Baggage: –           DocumentBehaviors: –
DocumentSplits: DocumentBehaviors
Behaviors: DocumentBehaviors, DocumentSplits
Splits: Baggage, Behaviors, DocumentSplits, ImageTypes, Locale, SASS, ThirdPartyScripts
Copy: Splits         Segment: Splits       Variables: Splits    Styles: Splits       Image: Splits
Links: Splits, Segment
Splash: Locale, Variables                  NotFound: Locale, Variables
TOC: Locale, Links, Variables              Index: Locale, Links, Variables
PDF: Splits, TOC
Page: Locale, Copy, Splits, Behaviors, Variables, Links, Styles, TOC, Image, PDF, Segment
Connect: Locale, Splash, Splits, TOC, Index, Page, Copy
Search: Connect
URL-Maps: Locale, Connect, Links, Copy
Report-Styles: Locale, Segment, Links      Report-Links: Locale, Segment, Links
Report-Accessibility: Locale, Links        Report-Filenames: Locale, Splits, Links
Report-Topics: Locale, Links               Report-Images: Locale, Splits, Links
Report-Conditions: Locale                  Report-Baggage-Files: Locale, Splits, Baggage
```

Read the installed `format.wwfmt` for the user's version before relying on this list.

## `files.info`

`Data/<TargetID>/files.info` records every file the build produced, with its dependencies, for incremental builds.

```xml
<Files version="1.0" xmlns="urn:WebWorks-Engine-Files-Schema">
  <File path="…\quantum-sync.wif" type="engine:wif" checksum="639077517772509816:73338"
        groupID="QeGxWoyPnS0" documentID="fID4z7dZCjw" pipeline="" actionchecksum="…" deploy="">
    <Depends path="…\quantum-sync.mdwif" checksum="639077517760986849:18546"
             groupID="QeGxWoyPnS0" documentID="fID4z7dZCjw" />
  </File>
</Files>
```

- `<File>` attributes: `path`, `displayname`, `type` (a `ParameterType`), `checksum` (`<UTC last-write ticks>:<length>`), `projectchecksum`, `groupID`, `documentID` (empty above their scope), `pipeline`, `actionchecksum` (hash of the producing action, so a changed transform invalidates the file), `category`, `use`, `deploy`.
- `location:*` types (`location:filesinfopath`, `location:outputpath`) record paths, not produced files.
- To find what produced an output file, search `files.info` for its path and walk the `<Depends>` back to the `.wif` and the source.
