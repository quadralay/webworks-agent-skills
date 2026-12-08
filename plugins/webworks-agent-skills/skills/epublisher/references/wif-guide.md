# WIF and the Data Directory

Input adapters turn each source document into WIF (WebWorks Intermediate Format), the XML that every format's transforms consume. Inspect it when content, styles, markers, or links are wrong in the output, to see whether the adapter or the format is at fault.

## Data Directory

```
<workspace-root>\<workspace-hash>\Data\
  <TargetID>\                       target-level files, files.info
    <GroupID>\
      <DocumentID>\                 per-document files
        <source-file>.<ext>wif      adapter pre-WIF (when the adapter writes one)
        <source-name>.wif           WIF
        toc_document.xml, behaviors_document.xml, …
```

- `<workspace-root>` is `%TEMP%\WebWorks\ePublisher` by default; the application config key `WorkspaceDirectoryPath` overrides it.
- `TargetID`, `GroupID`, and `DocumentID` come from the project file (`project-parsing-guide.md`).
- In Designer or Express, **View > Data Directory** (Ctrl+D) opens the active target's Data directory.
- `<workspace-hash>` = SHA-1 of the UTF-8 string `"<project file path>:<ProjectID>"`, XOR-folded to 10 bytes (`b[i] = h[2i] ^ h[2i+1]`), base64-encoded with `/`→`_`, `+`→`-`, and `=` removed.
- The pre-WIF extension is the source extension plus `wif` (`.md` → `.mdwif`, `.docx` → `.docxwif`, `.ditamap` → `.ditamapwif`). For Markdown++, the `.mdwif` is the source with includes, variables, and conditions already applied.
- Other per-document and target-level files are named after their pipeline type (`publish-pipeline-guide.md` § Execution), and `files.info` lists all of them.

## WIF Structure

```xml
<Document version="1.1" xmlns="urn:WebWorks-Document-Schema">
  <Styles>
    <ParagraphStyles>…</ParagraphStyles>
    <CharacterStyles>…</CharacterStyles>
    <MarkerStyles>…</MarkerStyles>
    <TableStyles>…</TableStyles>
    <GraphicStyles>…</GraphicStyles>
    <PageStyles>…</PageStyles>
  </Styles>
  <Content>
    <Paragraph id="p100003" stylename="Title 1">
      <Aliases><Alias value="quantum-sync-documentation" /></Aliases>
      <TextRun>
        <Marker id="m100006" name="Keywords">
          <TextRun id="tr100009"><Text value="quantum sync" /></TextRun>
        </Marker>
      </TextRun>
      <TextRun id="tr100018"><Text value="Quantum Sync Documentation" /></TextRun>
    </Paragraph>
  </Content>
</Document>
```

- WIF has no schema. The `version` attribute differs by adapter (the XML adapter writes `1.0`; Markdown++ and Word write `1.1`).
- `stylename` is the style that rules are looked up by (`format-traits-guide.md`). `id` is the element ID passed to `GetContextRule`.
- WIF files are large, so search them for the text, `stylename`, or `id` you need instead of reading them whole.
