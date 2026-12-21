# Workflow: Explore a Reverb Site with the Playwright CLI

The Playwright agent CLI (`@playwright/cli`, command `playwright-cli`; https://playwright.dev/agent-cli/introduction) keeps a headless browser open between shell commands. Use it to poke around one site with no fixed plan: following a report step by step, or trying UI that the look-around's step kinds don't cover. For a repeatable look, or anything you attach as evidence, use `workflows/look-around.md`; see its "Which one when".

Use the CLI, not the Playwright MCP server. Both drive the same browser, but the MCP server returns each snapshot into the conversation, while the CLI writes snapshots, screenshots and console logs to files and prints their paths. Don't drive a person's own browser (Claude in Chrome, Chrome DevTools MCP) for this.

## Setup, once per machine

The CLI is pre-1.0 and bundles its own Playwright build, which wants its own Chromium build. It can't reuse the Chromium installed for Python Playwright.

| Host | Setup |
|------|-------|
| Linux or WSL (Node 18+) | `npm install -g @playwright/cli@0.1.27`; with `PLAYWRIGHT_BROWSERS_PATH` set to a lasting folder, `npx playwright install chromium-headless-shell` (about 290 MB). Then `ldd "$PLAYWRIGHT_BROWSERS_PATH"/chromium_headless_shell-*/chrome-headless-shell-linux64/chrome-headless-shell \| grep 'not found'` lists the system libraries it lacks; install their packages with `sudo apt-get install` (on Ubuntu 22.04 under WSL only `libasound2` was missing). `npx playwright install-deps` also works but adds Xvfb and many font packages the headless shell doesn't need. |
| Windows (Node 18+) | `npm install -g @playwright/cli@0.1.27`. Its default browser is installed Google Chrome (`--browser=chrome`). |

From WSL, the CLI can't drive a Windows browser: a Linux process can't hand Chromium the pipe it is controlled through, so it exits with "Remote debugging pipe file descriptors are not open".

On Linux, set the browser in `.playwright/cli.config.json` in the folder you run from (the default `chrome` channel isn't installed there):

```json
{
  "browser": {
    "browserName": "chromium",
    "launchOptions": { "headless": true },
    "contextOptions": { "viewport": { "width": 1366, "height": 900 } }
  },
  "outputDir": "<scratch>/playwright-cli"
}
```

## A session

Serve the output folder over HTTP first; never open it as `file://`.

```bash
cd "<project>/Output/<Target>" && python3 -m http.server 8765 --bind 127.0.0.1 &   # note the PID
cd <folder with .playwright/cli.config.json>
playwright-cli open http://127.0.0.1:8765/index.html      # prints a summary and the snapshot's path
playwright-cli click e66                                  # a ref from the snapshot file
playwright-cli snapshot --filename=<scratch>/after.yml    # without --filename it prints the whole tree
playwright-cli screenshot --filename=<scratch>/after.png
playwright-cli close
kill <server PID>
```

Each command takes about a second once the browser is open. `open`, `click` and the other actions print the page URL, title and console error count, and write the new snapshot to a file in `outputDir`. Console messages go to a `console-*.log` file there. Snapshots go into the topic and search iframes, and give each element a ref (`e66`, or `f2e16` inside a frame) for the next command.

Read the snapshot file before the screenshot; see `workflows/look-around.md`, "Reading the results". Unlike the look-around, a CLI action does not wait for Reverb's runtime to settle, so if a snapshot looks half-loaded, take it again before calling it a defect.

Close the session (`close`, or `close-all`) and stop the server when you finish. `playwright-cli list` shows sessions still open.
