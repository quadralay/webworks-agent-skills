# Workflow: Look Around a Reverb Site

`look-around.py` walks a site in headless Chromium, screenshots every step at desktop and phone widths, and lists the errors seen at each step. Use it when someone has to see the output: judging what a build looks like, investigating a reported display problem, checking a UI change (SCSS, skin, toolbar, TOC, search). For a pass/fail on errors only, one site in CI or many outputs in a regression run, use the load test (`workflows/browser-testing.md`); it gives no screenshots to read.

```bash
py -3 -m pip install playwright && py -3 -m playwright install chromium     # once
py -3 scripts/look-around.py "<project>/Output/<Target>" --search <term> --landmark <id> --out <dir>
```

The target is an output folder, an `.html` file in it, or the http(s) URL of a published site. A folder is served on 127.0.0.1 at a free port for the run, never opened as `file://`; `--entry` names another entry page (`detect-entry-point.sh` gives the target's `entry_point`). The server and browser stop on every exit, Ctrl+C included (exit 130).

## The walk

The default walk runs at desktop (1366x900) and mobile (390x844); `--viewport desktop|mobile|WxH`, repeated, picks others. Each viewport starts in a fresh browser.

| # | Step | Does |
|---|------|------|
| 1 | entry | Loads the entry page |
| 2 | toc | Opens the menu if it is collapsed (narrow layouts) and expands the first collapsed TOC folder |
| 3 | topic | Opens the TOC entry after the selected one |
| 4 | search | With `--search`: types the term in the toolbar box (after the search button on narrow layouts) and presses Enter |
| 5 | landmark | With `--landmark`: loads a landmark ID (as `#/<id>`), a `#…` hash, or a CSH or other site-relative URL as a fresh page load |

`--steps <file.json>` (a JSON list) and `--step KIND[=VALUE]` (repeatable) replace steps 1-3; the walk still starts with the entry page, and `--search` and `--landmark` still add their steps. The script's docstring gives the JSON form of each kind.

| Kind | `--step` form | Does |
|------|---------------|------|
| goto | `goto=#/<id>` | Fresh load of a URL; `#…` is on the entry page, a path is relative to the site |
| click | `click=<selector>`, `click=text=<visible text>` | Playwright selector, or exact visible text |
| type | `type=<text>` | Types into the focused element; JSON `{"selector", "text"}` fills an input |
| press | `press=Enter` | Key press |
| wait | `wait=<selector>` | Until the selector is visible |
| scroll | `scroll=600`, `scroll=<selector>` | Scrolls the shell window by pixels, or brings the selector into view |
| viewport | `viewport=1024x768` | Resizes the browser |
| screenshot | `screenshot=<name>` | Extra capture; JSON `"full_page": true` for the whole page |
| menu | `menu` | Opens the navigation menu if collapsed |
| toc | `toc`, `toc=<title>` | Expands the first collapsed folder, or opens the entry with that title |
| topic | `topic` | Opens the TOC entry after the selected one |
| search | `search=<term>` | Searches from the toolbar |

In JSON, any step can add `"name"` (the screenshot's name) and `"frame": "page"` or `"search"` to act inside the topic or search iframe. `click` and `wait` use the first visible match; topic text and breadcrumbs are inside the topic iframe, so they need `"frame": "page"`.

Every step ends with a screenshot, taken once Reverb is idle: `preload` gone from `body#connect_body`, `#page_loading` hidden, the step's runtime message received (`page_load_complete` for a page, `search_complete` for search results), no request in flight, no CSS animation running, fonts loaded, and no runtime message for 300 ms. Rendering is fixed (device scale 1, reduced motion, en-US, UTC, light scheme, pointer parked off the page, animations stopped for the capture), so two runs over the same output give identical PNGs.

## Output

`<out>/<viewport>/NN-<step>.png`, plus `summary.md` and `summary.json` listing each step's result, screenshot, URL and events. The script prints the path of `summary.md`.

| Event | Means |
|-------|-------|
| `console-error`, `console-warning` | Console messages from the shell or any iframe |
| `pageerror` | An uncaught exception |
| `http` | A response with status 400 or higher |
| `requestfailed` | A request that got no response |
| `not-found` | The page shown is `not-found.html`: a missing page or an unknown landmark |

Exit 0 means every step ran, whatever the events; 1 means a step failed (selector missing, Reverb never finished loading, timeout), and that viewport's walk stops after screenshotting the failure; 2 means it cannot run (bad arguments, no Playwright).

## Reading the screenshots

Open every PNG and check:

| Look for | Likely cause |
|----------|--------------|
| Spinner or blank shell at entry | First page never rendered; run `workflows/output-linting.md` |
| Icons as empty boxes or letters, text in a fallback font | Icon font or CSS did not load; check the step's `http` events |
| TOC empty or short | Parcels did not load; lint, then check `#parcels` |
| Overlapping panes, a cut-off toolbar, sideways scrolling on mobile | Layout CSS; compare with the other viewport |
| UI labels in the wrong language, raw keys, literal `$name;` text | Locale strings (`references/customization-conventions.md`), or a Markdown++ variable (markdown-integration skill) |
| Empty topic area with a TOC selection | The page failed to load; check `pageerror` and `http` events |
| No results for a term the content has | Search index; check the search step's events |
| Mobile: the menu does not cover the page at `toc`, or stays open at `topic` | Narrow-layout menu behavior |
| Landmark lands on the wrong page | Compare with `resolve-landmarks.py resolve <id>` |

The Assistant tab shows "Preview only" on 127.0.0.1; that is expected (`references/runtime-rendered-ui.md`).

Report each finding as viewport, step number and name, screenshot path, one line on what is wrong, and that step's events. Attach the screenshots that show it, and say in one line that the rest look as expected.
