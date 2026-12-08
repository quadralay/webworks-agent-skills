# Workflow: CSH Link Analysis

`url_maps.xml` sits at the output root (`output_dir` from `detect-entry-point.sh`). It is written by `Formats/Shared/reverb/url_maps.xsl` when the target setting *Generate URL Entry Map file* (`connect-url-maps`, default true) is on; *URL Entry Map filename* (`connect-url-maps-name`, default `url_maps.xml`) renames it. With Generate Groups off (a shell build) it is written with an empty TopicMap.

```bash
python scripts/parse-url-maps.py "<output-dir>/url_maps.xml" [json|table] --check
```

Exit 0 clean, 1 when `--check` finds problems, 2 when the file is missing or not XML. JSON (with `--check`): `{topics: [{topic_id, context, url, exact_url, static_url, title}], missing_files: [...], duplicates: [{context, topic_id, count}]}`.

## Structure

```xml
<Report version="1.0" xmlns="urn:WebWorks-Reports-Schema">
  <Project projectID="…" formatVersion="…" runtimeVersion="…">
    <Entry name="default" href="index.html"/>
    <TopicMap>
      <Topic context="<group context>" topic="whats_new" path="Getting Started\whats_new.html"
             title="What's New" href="index.html#context/whats_new"
             hrefExact="index.html#context/<group context>/whats_new" groupID="…" documentID="…"/>
    </TopicMap>
    <PageMap>…</PageMap>        <!-- every page: basename, path, title, href="index.html#page/…" -->
    <BaggageMap>…</BaggageMap>  <!-- copied baggage files -->
  </Project>
</Report>
```

| Attribute | Meaning |
|-----------|---------|
| `topic` | The CSH topic name (a paragraph's `topic` in the build's link data) |
| `context` | The group's context; `hrefExact` uses it |
| `href` | `<entry>#context/<topic>`: opens the first group that has the topic |
| `hrefExact` | `<entry>#context/<context>/<topic>`: opens it in that group |
| `path` | Windows path of the page, relative to `url_maps.xml` (the no-JavaScript link) |
| `title` | The page's title |

## Reading `--check`

- **Missing files** mean a partial or stale deploy, not a topic dropped from the build; entries come from the same build's links.
- **Duplicates** are reported only within one context. The same topic in several groups is legal: `href` picks the first, `hrefExact` disambiguates.
