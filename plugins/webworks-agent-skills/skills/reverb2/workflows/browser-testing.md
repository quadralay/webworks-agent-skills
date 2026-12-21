# Workflow: Browser Load Test

Run `workflows/output-linting.md` first; only load-test output that lints clean. To see the site rather than get a pass/fail, use `workflows/look-around.md`.

```bash
py -3 -m pip install playwright && py -3 -m playwright install chromium     # once
INFO=$(bash scripts/detect-entry-point.sh <project.wep> [target])
py -3 scripts/look-around.py "$(echo "$INFO" | jq -r .output_dir)" --load-test \
  --entry "$(echo "$INFO" | jq -r .entry_point)" \
  --format-settings "$(echo "$INFO" | jq -c .format_settings)" [--screenshot load.png] [--timeout MS]
```

It serves the output folder on 127.0.0.1, loads the entry page in headless Chromium at 1366x900, and prints JSON. `--timeout` (ms, default 30000) applies to the navigation and to the load wait. It does not test opening `index.html` from disk (`file://`).

## Pass or fail

`success` (= `preloadCleared`, = `reverbLoaded`, exit 0) means `preload` was removed from `body#connect_body`. `connect.js` removes it when the first content page, or the not-found page, renders in `#page_iframe`. Everything else is a diagnostic:

- `parcelsLoadedAll` can be true on a stuck build (a failed parcel counts as loaded) and false on a healthy one (loading is deferred). Never pass on it.
- `errors` (console errors, uncaught exceptions, responses with status 400 or higher, failed requests) can be empty on a stuck build, because `connect.js` catches its exceptions. `warnings` holds console warnings.
- `components` (`toolbar`, `header`, `footer`, `toc`, `content`) record what rendered: `#toolbar_div`, `#header_div`, `#footer_div` (or a page-end `.ww_skin_footer` inside `#page_div`), `#toc`, and `#page_div` containing `#page_iframe`.
- `formatSettingsMismatches` compares the passed `format_settings` with what rendered.

A pass that lands on the not-found page (for example a deep link to a missing topic) still clears `preload`. Check the screenshot when the entry page carries a hash.

## When it fails

| Symptom | Next step |
|---------|-----------|
| `preloadCleared: false`, `parcelsLoadedAll: true` | First page never rendered: read `diagnostics.firstPageLoaded`, the screenshot, then `connect.js` and the `#parcels` manifest; lint again |
| Warning about `bodyId` | The entry page isn't the Reverb shell |
| Large build times out | Raise `--timeout`; a stuck build fails at any timeout |
| Assistant shows "Preview only" | Expected on `file:` and loopback hosts (`references/runtime-rendered-ui.md`) |
