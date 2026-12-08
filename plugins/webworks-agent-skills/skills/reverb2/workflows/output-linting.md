# Workflow: Output Linting (static pre-flight)

`lint-output.py` finds structural breakage that hangs the Reverb runtime silently (spinner, no console error), without a browser. Run it before the browser test, in CI, and always on output assembled from more than one build (federated composition, manifest splices, hand edits, any formatter run over the HTML). For a composed mirror, read `references/federation-architecture.md` § The composed mirror first: mixed GroupIDs and hashes across parcels are correct there.

```bash
python scripts/lint-output.py "<output-dir>" [--json] [--strict] [--no-color]
```

`<output-dir>` contains `index.html`. The linter assumes that entry name; if the target sets a different *Entry* (`connect-entry`), it reports `index.html` missing under `self-closed-element`.

| Exit | Meaning |
|------|---------|
| 0 | No errors (and no warnings under `--strict`) |
| 1 | Errors, or warnings under `--strict`, or no `index.html` |
| 2 | `<output-dir>` missing, not a directory, or unreadable |

With `--json`, gate on `success` (it already applies `--strict`): `{tool, output_dir, success, summary: {errors, warnings, total}, findings: [{check, severity, file, line?, col?, message, snippet?}]}`.

## Checks and fixes

| Check | Severity | Finding | Fix |
|-------|----------|---------|-----|
| `self-closed-element` | error | A non-void element written self-closed (`<div/>`, `<script/>`, `<iframe/>`) in `index.html`, `search.html`, `splash.html`, `not-found.html`, or a parcel's `<Name>.html` / `<Name>_ix.html`. In `text/html` the `/` is ignored and the element swallows the rest of the page. Void elements and `<svg>`/`<math>` content are exempt | Emit a real close tag; usually an XML formatter was run over the output. Stop it or use an HTML-aware one |
| `manifest-parcel-groupid` | error | The `#parcels` anchor `<a id="<ctx>:<GID>" href="<Name>.html">` names a GroupID the parcel's own `id:` / `toc:` / `data:` / `page:` ids don't use, or the anchor disagrees with its `<li id="group:<GID>">`. `connect.js` looks the parcel's data up by that GroupID | Rebuild parcel and manifest entry together, or splice by GroupID (federated composition does) |
| `parcel-deploy-unit` | error | A manifest parcel lacks `<Name>.html`, `<Name>/`, or a chunk the output requires: `_lx.js` and `_sx.js` when `scripts/connect.js` fetches them (output has no `_lx.js` through 2025.1); `_ix.html` only when `index.html` has the Index tab (Generate Index, default off) | Deploy the whole unit; a parcel is not one folder |
| `reference-integrity` | warn | A local `<script src>` or `<link href>` in `index.html` is missing on disk (remote and `data:` refs skipped) | Deploy the asset or fix the reference |
| `splash-groups-container` | warn | `splash.html` has no `id="splash_groups"` while this build's `page.js` renders the Groups Grid into it (2026.1+, EPUB2907); skipped for older output | A `Splash.asp` override copied from an older format (through 2025.1): re-base it, or add `<nav id="splash_groups" class="ww_skin_splash_groups">` back. Ignore if the splash was redesigned on purpose |

To add a check: a `check_*` function in `lint-output.py` that appends `Finding`s, called from `lint()`, plus a scenario in `tests/verify-lint-output.py`.
