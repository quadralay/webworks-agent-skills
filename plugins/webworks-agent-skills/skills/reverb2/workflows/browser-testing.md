# Workflow: Browser Testing

Run `workflows/output-linting.md` first; only load-test output that lints clean.

```bash
bash scripts/setup-dependencies.sh                      # once: puppeteer-core, Node 18+
CHROME=$(bash scripts/detect-chrome.sh)                 # or set CHROME_PATH
INFO=$(bash scripts/detect-entry-point.sh <project.wep> [target])
ENTRY_URL=$(echo "$INFO" | jq -r .entry_url)            # without a project: file:///…/index.html
node scripts/browser-test.js "$CHROME" "$ENTRY_URL" "$(echo "$INFO" | jq -c .format_settings)" [--vanilla]
```

Environment: `TIMEOUT` (ms, default 30000; applied to navigation and to the load wait separately), `SCREENSHOT_PATH`, `VANILLA=1` (same as `--vanilla`), `DEBUG=1`.

## Pass or fail

`success` (= `preloadCleared`, = `reverbLoaded`, exit 0) means `preload` was removed from `body#connect_body`. `connect.js` removes it when the first content page, or the not-found page, renders in `#page_iframe`. Everything else is a diagnostic:

- `parcelsLoadedAll` can be true on a stuck build (a failed parcel counts as loaded) and false on a healthy one (loading is deferred). Never pass on it.
- `errors` can be empty on a stuck build, because `connect.js` catches its exceptions.
- `components` (`toolbar`, `header`, `footer`, `toc`, `content`) record what rendered: `#toolbar_div`, `#header_div`, `#footer_div` (or a page-end `.ww_skin_footer` inside `#page_div`), `#toc`, and `#page_div` containing `#page_iframe`.
- `formatSettingsMismatches` compares the passed `format_settings` with what rendered.

A pass that lands on the not-found page (for example a deep link to a missing topic) still clears `preload`. Check the screenshot when the entry URL carries a hash.

## Bypass and vanilla modes

By default Chrome runs with `--disable-web-security --allow-file-access-from-files`, which hides breakage that only happens when a user double-clicks `index.html`. For output that people open from disk, run again with `--vanilla`. Passing by default but failing vanilla means the output is broken on plain `file://`.

## When it fails

| Symptom | Next step |
|---------|-----------|
| `preloadCleared: false`, `parcelsLoadedAll: true` | First page never rendered: read `diagnostics.firstPageLoaded`, the screenshot, then `connect.js` and the `#parcels` manifest; lint again |
| Fails only with `--vanilla` | `file://`-only breakage (cross-origin iframe access): serve over HTTP or fix the cause |
| Warning about `bodyId` | The URL isn't the Reverb shell entry page |
| Large build times out | Raise `TIMEOUT`; a stuck build fails at any timeout |
| Assistant shows "Preview only" | Expected on `file:` and loopback hosts (`references/runtime-rendered-ui.md`) |
