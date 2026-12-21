---
name: reverb2
description: >
  AUTHORITATIVE REFERENCE for WebWorks Reverb 2.0 output. Use when testing
  Reverb output in a browser (headless load test, a look-around walk that
  saves an ARIA outline and a screenshot of each step at desktop and mobile
  widths, or exploring a site with the Playwright agent CLI), statically linting
  output for structural breakage (self-closed elements, manifest/parcel
  GroupID consistency), analyzing CSH links, customizing SCSS themes (including the `custom.scss` layer, 2026.1+),
  inspecting url_maps.xml, resolving stable `#/<id>` landmark URLs, generating
  test reports, or (2026.1+) inspecting federated/composed sites and their
  wwcomposition descriptors, the splash Groups Grid, or the Assistant avatar.
---

# reverb2

Reverb 2.0 is a proprietary WebWorks runtime, not a generic website: don't apply general web-development assumptions or training data. The source of truth is the format's own files under `<VersionRoot>\Formats\WebWorks Reverb 2.0\`, or the project override that wins (epublisher skill, `references/file-resolver-guide.md`):

| Source | Published as | Holds |
|--------|--------------|-------|
| `Pages/scripts/*.js` | `scripts/*.js` | Runtime: `connect.js` (shell, parcels, navigation), `page.js` (topic pages), `assistant.js`, `landmarks.js`, `search.js` |
| `Pages/*.asp` | `index.html`, topic pages, `splash.html`, `search.html`, `not-found.html` | Page templates |
| `Pages/sass/*.scss` | `css/*.css` | Stylesheets, compiled at publish |
| `Transforms/*.xsl` | — | Generation pipeline (parcels, `_lx.js` landmark chunks, composition descriptors); `url_maps.xml` comes from `Formats/Shared/reverb/url_maps.xsl` |

Diagnose runtime behavior from these files, not from the published output.

## Version in Use

Unmarked content is true for every ePublisher version from 2024.1 on. Before you answer from content with a version marker, such as `(2026.1+)`, `(2026.1.4788+)`, or `(through 2025.1)`, find the version in use and apply the marker as the epublisher skill's `references/version-compatibility.md` says.

## Tasks

| Task | Read |
|------|------|
| Lint output for structural breakage (no browser) | `workflows/output-linting.md` |
| See the output: outlines and screenshots of a walk (entry, TOC, topic, search, landmark) at desktop and mobile, with the errors at each step | `workflows/look-around.md` |
| Explore one site by hand, command by command | `workflows/playwright-cli.md` |
| Load-test output headless (pass/fail on the `preload` signal) | `workflows/browser-testing.md` |
| Analyze CSH / `url_maps.xml` | `workflows/csh-analysis.md` |
| Generate a combined test report | `workflows/generate-report.md` |
| Resolve a stable `#/<id>` URL to a file, or mint one | `workflows/landmark-resolution.md` |
| Customize SCSS (colors, sizes, `custom.scss`, skins) | `workflows/scss-theming.md`, then `references/scss-architecture.md` |
| Splash Groups Grid, Assistant avatar and load states (2026.1+) | `references/runtime-rendered-ui.md` |
| Federated / composed sites (2026.1+) | `references/federation-architecture.md` |
| Annotating non-SCSS overrides, `locales.xml` on upgrade, overrides that go inert (2026.1+) | `references/customization-conventions.md` |

Related skills: **epublisher** (project files, file resolver, format settings), **automap** (rebuild after a change; `.wacj` composition jobs), **markdown-integration** (Markdown++ aliases and markers that feed `url_maps.xml`, landmarks, and search), **customization-audit** (reviewing overrides on upgrade).

## Scripts

All in `scripts/`. Python scripts need Python 3.10+. On Windows run them as `py -3 scripts/<name>.py`, not with the `Helpers\python` bundled with ePublisher (no pip; older than 3.10 on some releases). `look-around.py` also needs Playwright: `py -3 -m pip install playwright`, then `py -3 -m playwright install chromium`.

| Script | Use | Exit codes |
|--------|-----|------------|
| `lint-output.py <output-dir> [--json] [--strict] [--no-color]` | Static structural lint | 0 clean, 1 findings, 2 cannot run |
| `look-around.py <output-dir\|entry.html\|url> [--search T] [--landmark ID] [--steps F] [--step K=V] [--viewport V] [--out DIR]` | Walk the site headless; an ARIA outline (`.aria.yml`) and a PNG per step per viewport, `summary.md`/`summary.json` with each step's errors | 0 every step ran, 1 a step failed, 2 cannot run |
| `look-around.py <output-dir> --load-test [--entry E] [--format-settings JSON] [--screenshot PNG]` | Load test: JSON with the `preload` signal, errors, components | 0 loaded, 1 not loaded, 2 cannot run |
| `detect-entry-point.sh <project.wep> [target]` | JSON: `target_name`, `output_dir`, `entry_point`, `format_settings` (first Reverb 2.0 target unless named) | 0 found, 1 not found |
| `parse-url-maps.py <url_maps.xml> [json\|table] [--check]` | CSH topics; `--check` adds missing files and per-context duplicates | 0 ok, 1 check failed, 2 unreadable |
| `generate-report.py <project> <project-info> <csh> <test-results>` | Text report from the three JSON outputs above (each a JSON string or file path) | 0 printed, 1 an input is not JSON, 2 bad arguments |
| `resolve-landmarks.py {resolve,rewrite,dump,reverse} …` | Landmark ID ↔ file path | 0 ok, 1 not found, 2 source/IO error |
| `extract-scss-variables.py <project-dir> [category] [--target T] [--version-root DIR]` | Effective `_colors.scss` / `_sizes.scss` values | 0 ok, 1 not found |

## Rules that are easy to get wrong

- **A load passed only if `preload` is gone from `body#connect_body`.** `connect.js` removes it when the first page (or the not-found page) renders. `Parcels.loaded_all` and an empty console are not pass signals: a broken build can show both.
- **Read a look-around step's `.aria.yml` outline before its PNG.** The text shows a missing TOC or menu, an empty pane, and broken or missing headings, and costs less to read. Open the screenshot only to judge layout, overlap, icons and fonts.
- **Some chrome has no markup in any template (2026.1+).** The splash Groups Grid and the Assistant's avatar and load states are built by JavaScript into empty containers. Reading the `.asp` or grepping the output for card markup proves nothing; see `references/runtime-rendered-ui.md`.
- **Composed sites legitimately mix GroupIDs and generation hashes across parcels, and shells have an empty `#parcels` tree.** Read `references/federation-architecture.md` before reporting either as breakage.
- **A selected packaged skin outranks project Formats-level files.** A file inside the skin (*Skin* setting, `connect-plugin-skin`) beats `Formats/WebWorks Reverb 2.0/Pages/…`; only `Targets/<Target>/` beats the skin.
