# Workflow: Landmark Resolution

Reverb 2.0 stable links have the form `<prefix>#/<id>`, for example `https://static.webworks.com/docs/epublisher/latest/help/#/xslt-extensions`. The runtime (`scripts/landmarks.js`) resolves them through landmark chunks: one `<Group>_lx.js` per top-level group at the output root, shaped `var landmarks={"f":[files],"a":["",anchors],"e":[[fi,ai,id],…]};Landmarks.Advance(landmarks);`. `scripts/resolve-landmarks.py` does the same without a browser.

## Commands

```bash
python scripts/resolve-landmarks.py resolve <id>   <source>     # -> file.html or file.html#anchor
python scripts/resolve-landmarks.py rewrite <url>  [<source>]   # -> <prefix><path>; an http(s) URL implies --remote-base-url
python scripts/resolve-landmarks.py reverse <path> <source> [--first | --anchor <a>]   # -> IDs bound to a file
python scripts/resolve-landmarks.py dump           <source> [--out f.json | --table]
```

| Source (exactly one) | Use |
|----------------------|-----|
| `--from <chunk-or-dir>` | Local output; a directory merges every `*_lx.js` in it |
| `--remote-base-url <url>` | A published mirror; chunks are fetched and cached |
| `--lookup-table <dump.json>` | A `dump` artifact (`resolve`, `rewrite`, `reverse`), offline. `tests/fixtures/epublisher-designer-2026.1-help-lookup.json` covers the ePublisher Designer 2026.1 help |

Other flags: `--json` (`resolve`, `reverse`), `--base-url <url>` (`rewrite`: replace the prefix), remote only: `--no-cache`, `--cache-ttl <s>` (default 86400), `--cache-dir <path>`, `--http-timeout <s>` (default 10).

| Exit | Meaning |
|------|---------|
| 0 | Resolved |
| 1 | Not found: ID not in the index, no ID after `#/`, malformed percent-encoding, path or anchor not bound (`reverse`), or no source given |
| 2 | Source failure: path missing, no `*_lx.js` found, malformed chunk, HTTP 4xx/5xx, timeout, DNS/TLS error, bad lookup table or `format_version` |

## Rules

- **IDs are opaque.** Builds emit 16-hex (default), 8-hex, or Source ID (the heading's alias) per paragraph style (*Landmark ID Format*). Don't validate them; pass whatever follows `#/`. Percent-encoded IDs are decoded, as the runtime does.
- **A miss usually means a missing chunk.** Point `--from` at the directory holding every `*_lx.js`, or use the remote mirror, not one chunk.
- **Results match the runtime.** `resolve` returns `file` or `file#anchor`, last write per ID winning (usually the `file#<id>` row). `reverse` returns the bindings the runtime's `GetIdByPath` sees plus every ID that resolves to the file; `--first` gives the page-level one. `reverse` with `--lookup-table` can't see a page-level row that a later row for the same ID overwrote; use a chunk source for `--first`.
- **Paths for `reverse`** are matched raw or percent-encoded (multi-group builds store encoded paths). Leave `#anchor` out of the path; use `--anchor`. Separators and `./` are not normalized.
- **Remote `rewrite`** percent-quotes the path so the URL can be fetched directly; paths already encoded in the chunks are not double-encoded.
- **Minting a stable link:** `reverse <path> --first`, then `<prefix>#/<id>`. Prefer a Source ID: it survives moving or renaming the document while the alias stays. A hashed ID is a hash of the document's path in its project or job plus the heading's alias or ID, so it survives rebuilds but changes when the document moves or is renamed.

## Remote mode

Chunk discovery, first that finds any: (1) the landing page's `#parcels` manifest (each anchor `href="<Name>.html"` → `<Name>_lx.js`, as `connect.js` derives them; this is how Reverb 2.0 loads chunks); (2) an `_lx-manifest.json` at the base URL (not emitted by Reverb); (3) `<script src="…_lx.js">` tags in the landing page. Nothing found → exit 2 naming each path tried.

Cache: per base URL under `%LOCALAPPDATA%\webworks\reverb-landmarks\` (Windows), `~/Library/Caches/webworks/reverb-landmarks/` (macOS), `$XDG_CACHE_HOME/webworks/reverb-landmarks/` or `~/.cache/…` (Linux). After `--cache-ttl` the landing page is re-read; if its generation hash (the `?v=` on `connect.js`) changed, every chunk is re-fetched. A page with no hash falls back to TTL only, with a warning. `--no-cache` forces a refetch; deleting the directory is safe. `HTTP_PROXY`/`HTTPS_PROXY`/`NO_PROXY` are honored; transient 5xx and timeouts get 3 attempts.

## Examples

```bash
python scripts/resolve-landmarks.py rewrite "https://static.webworks.com/docs/epublisher/latest/help/#/xslt-extensions"
# https://static.webworks.com/docs/epublisher/latest/help/Advanced%20Customizations_%20Overrides_%20and%20Extensions/_xslt-extensions.04.1.html#xslt-extensions

python scripts/resolve-landmarks.py reverse "Advanced Customizations_ Overrides_ and Extensions/_xslt-extensions.04.1.html" \
    --first --remote-base-url https://static.webworks.com/docs/epublisher/latest/help/
# xslt-extensions

python scripts/resolve-landmarks.py reverse "Group/page.html" --json --from ./output/
# {"path": "Group/page.html", "matches": [{"id": "…", "anchor": ""}, {"id": "…", "anchor": "wwp100"}]}
# a miss: exit 1, and with --json {"path": …, "matches": [], "error": "<reason>"}
```

For bulk rewriting, `dump` once and query the artifact with `--lookup-table`, or parse it.

## Dump artifact

```json
{
  "format_version": 1,
  "source": {"type": "remote-base-url", "base_url": "https://…/help/", "chunks_found": 10, "captured_at": "2026-12-08T00:00:00Z"},
  "landmarks": {"xslt-extensions": {"file": "Advanced%20Customizations_%20Overrides_%20and%20Extensions/_xslt-extensions.04.1.html", "anchor": "xslt-extensions"}}
}
```

- `source.type` is `local-directory` (with `path`) or `remote-base-url` (with `base_url`).
- `landmarks` maps each ID (sorted, raw UTF-8) to its last-write `{file, anchor}`; `anchor` may be empty. Files appear as stored in the chunks.
- Output is deterministic except `captured_at`. Any `format_version` other than 1 is refused with exit 2.
