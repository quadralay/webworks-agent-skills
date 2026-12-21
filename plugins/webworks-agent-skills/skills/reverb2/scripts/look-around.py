#!/usr/bin/env python3
"""
look-around.py

Walks a Reverb 2.0 site in headless Chromium (Playwright). At every step it
saves a screenshot and an ARIA outline (NN-<step>.aria.yml: the shell and the
visible topic and search frames, from Locator.aria_snapshot()), and records the
console errors, page errors and failed requests seen at each step. With --load-test it only loads the entry page and prints the load
test JSON instead.

A folder (or a file inside one) is served from 127.0.0.1 on a free port for
the run, never opened as file://. A URL is opened as given. The server and the
browser are stopped on every exit path, Ctrl+C included.

Usage:
    python look-around.py <output-dir|entry.html|url> [--out DIR]
        [--steps steps.json] [--step KIND[=VALUE] ...]
        [--search TERM] [--landmark ID|URL]
        [--viewport desktop|mobile|WxH ...] [--timeout MS]
    python look-around.py <output-dir|entry.html|url> --load-test [--entry E]
        [--format-settings JSON] [--screenshot PNG] [--timeout MS]

Without --steps or --step the walk is: entry page, expand a TOC folder, open
the next topic; --search and --landmark add a step each. Steps, as JSON list
items (--step KIND=VALUE gives the string forms):
    {"goto": "#/<id>"}                  fresh load of a URL; "#..." is on the
                                        entry page, a path is relative to the site
    {"click": "<selector>"}             Playwright selector (text=..., css)
    {"click": {"text": "Install"}}      click by exact visible text
    {"type": {"selector": "#search_input", "text": "x"}}
                                        fill an input (a plain string types
                                        into the focused element)
    {"press": "Enter"}                  key press on the focused element
    {"wait": "<selector>"}              wait until the selector is visible
    {"scroll": 600}                     scroll the shell window (connect.js grows
                                        #page_iframe to its content), or the
                                        named frame; {"selector": ...} scrolls
                                        an element into view
    {"screenshot": "name"}              extra capture; "full_page": true allowed
    {"viewport": "390x844"}             resize the browser
    {"menu": true}                      open the navigation menu if collapsed
    {"toc": ""}                         expand the first collapsed TOC folder
    {"toc": "Title"}                    open the TOC entry with that title
    {"topic": true}                     open the TOC entry after the selected one
    {"search": "term"}                  search from the toolbar
Any step may add "name" and "frame" ("page" or "search" for the topic or
search iframe). Every step ends with a screenshot and an outline.

Exit codes:
    0 - Every step ran (look-around); Reverb finished loading (--load-test).
    1 - A step failed to run; Reverb never finished loading (--load-test).
    2 - Cannot run: bad arguments, missing folder, Playwright not installed.
"""

import sys

# Fail clearly on an old interpreter before any import or annotation that
# needs a newer one (PEP 585 hints raise TypeError on 3.8, PEP 604 on 3.9).
if sys.version_info < (3, 10):
    sys.exit('This tool requires Python 3.10 or later; found Python '
             + sys.version.split()[0]
             + '. On Windows, run it with the Python launcher: py -3 '
             + ' '.join(sys.argv))

import argparse
import contextlib
import functools
import http.server
import json
import os
import re
import signal
import threading
import time
import urllib.parse
from dataclasses import dataclass, field
from pathlib import Path

try:
    from playwright.sync_api import Error as PlaywrightError, sync_playwright
except ImportError:
    class PlaywrightError(Exception):  # type: ignore[no-redef]
        """Stand-in when Playwright is missing; nothing raises it."""

    sync_playwright = None

# ANSI color codes (shared house style across skill tools)
RED = '\033[0;31m'
GREEN = '\033[0;32m'
YELLOW = '\033[1;33m'
NC = '\033[0m'

DEBUG = os.environ.get('DEBUG', '0') == '1'

EXIT_OK = 0
EXIT_STEP_FAILED = 1
EXIT_CANNOT_RUN = 2

VIEWPORTS = {
    'desktop': (1366, 900),
    'mobile': (390, 844),
}
DEFAULT_VIEWPORTS = ('desktop', 'mobile')
DEFAULT_TIMEOUT_MS = 30_000
ENTRY_CANDIDATES = ('index.html', 'splash.html')

# Settle: the step is done once the runtime is idle for this long.
QUIET_MS = 300
POLL_MS = 50

STEP_KINDS = ('goto', 'click', 'type', 'press', 'wait', 'scroll', 'screenshot',
              'viewport', 'menu', 'toc', 'topic', 'search')
FRAMES = {'page': '#page_iframe', 'search': '#search_iframe'}
_IGNORED_URL_PREFIXES = ('data:', 'blob:', 'javascript:', 'about:')

# Runs in every frame before any page script. The top frame counts the
# runtime's postMessage traffic: page.js and search.js post
# page_load_complete / search_complete to the shell (connect.js) when a page
# or a result list has rendered.
INIT_SCRIPT = """
(function () {
  if (window.top !== window || window.__lookAround) { return; }
  var state = { actions: {}, last: 0 };
  window.__lookAround = state;
  window.addEventListener('message', function (event) {
    var action;
    try { action = JSON.parse(event.data).action; } catch (ignore) { return; }
    if (typeof action !== 'string') { return; }
    state.actions[action] = (state.actions[action] || 0) + 1;
    state.last = performance.now();
  }, true);
})();
"""

# Reads the runtime's state in the top frame. connect.js removes 'preload'
# from body#connect_body when the first page renders, and shows #page_loading
# while a later page loads.
STATE_SCRIPT = """
() => {
  var body = document.body;
  var loading = document.getElementById('page_loading');
  var la = window.__lookAround || { actions: {}, last: 0 };
  var running = 0;
  var docs = [document];
  var frames = document.querySelectorAll('iframe');
  for (var i = 0; i < frames.length; i++) {
    try { if (frames[i].contentDocument) { docs.push(frames[i].contentDocument); } } catch (ignore) {}
  }
  docs.forEach(function (doc) {
    if (!doc.getAnimations) { return; }
    doc.getAnimations().forEach(function (a) {
      var timing = a.effect && a.effect.getComputedTiming ? a.effect.getComputedTiming() : {};
      if (a.playState === 'running' && timing.iterations !== Infinity) { running++; }
    });
  });
  return {
    shell: !!body && body.id === 'connect_body',
    preload: !!body && body.classList.contains('preload'),
    pageLoading: !!loading && getComputedStyle(loading).display !== 'none',
    actions: la.actions,
    quietMs: la.last ? performance.now() - la.last : 1e9,
    animations: running,
    readyState: document.readyState
  };
}
"""

MENU_OPEN_SCRIPT = """
() => {
  var p = document.getElementById('presentation_div');
  var l = document.getElementById('layout_div');
  if (!p) { return null; }
  var narrow = !!l && l.classList.contains('layout_narrow');
  var open = p.classList.contains('menu_open');
  return open && !(p.classList.contains('menu_initial') && narrow);
}
"""

# Load-test diagnostics (secondary to the preload signal).
DIAGNOSTICS_SCRIPT = """
() => {
  var body = document.body;
  var parcels = (typeof Parcels !== 'undefined' && Parcels !== null) ? Parcels : null;
  var connect = (typeof Connect !== 'undefined' && Connect !== null) ? Connect : null;
  return {
    bodyId: body ? body.id : null,
    hasPreloadClass: body ? body.classList.contains('preload') : null,
    parcelsDefined: parcels !== null,
    parcelsLoadedAll: parcels ? (parcels.loaded_all === true) : null,
    firstPageLoaded: connect ? (connect.first_page_loaded === true) : null,
    readyState: document.readyState
  };
}
"""

COMPONENTS_SCRIPT = """
() => {
  function filled(id) { var e = document.getElementById(id); return e !== null && e.childNodes.length > 0; }
  function logo(sel) { var e = document.querySelector(sel); return e ? (e.src || 'present') : null; }
  var toc = document.getElementById('toc');
  var endOfLayout = filled('footer_div');
  var endOfPage = document.querySelector('#page_div .ww_skin_footer') !== null;
  var iframe = document.getElementById('page_iframe');
  return {
    toolbar: { present: filled('toolbar_div'), logo: logo('.ww_skin_toolbar_logo'),
               searchPresent: document.querySelector('.ww_skin_search_form') !== null },
    header: { present: filled('header_div'), logo: logo('.ww_skin_header_logo') },
    footer: { present: endOfLayout || endOfPage,
              type: endOfLayout ? 'end-of-layout' : (endOfPage ? 'end-of-page' : 'none'),
              logo: logo('.ww_skin_footer_logo') },
    toc: { present: filled('toc'),
           expanded: !!toc && (toc.classList.contains('expanded') || toc.style.display !== 'none'),
           itemCount: toc ? toc.querySelectorAll('.ww_skin_toc_entry').length : 0 },
    content: { present: document.getElementById('page_div') !== null, hasIframe: iframe !== null,
               iframeSrc: iframe ? iframe.src : null }
  };
}
"""


def ensure_utf8() -> None:
    """Make this tool Unicode-safe regardless of the caller's environment."""
    os.environ.setdefault('PYTHONUTF8', '1')
    for stream in (sys.stdout, sys.stderr):
        try:
            stream.reconfigure(encoding='utf-8')
        except (AttributeError, ValueError):
            pass


def debug_log(message: str) -> None:
    if DEBUG:
        print(f"{YELLOW}[DEBUG]{NC} {message}", file=sys.stderr)


def info_log(message: str) -> None:
    print(f"[INFO] {message}", file=sys.stderr)


def error_log(message: str) -> None:
    print(f"{RED}[ERROR]{NC} {message}", file=sys.stderr)


class StepError(Exception):
    """A step could not run (selector missing, load never finished, timeout)."""


class UsageError(Exception):
    """Bad arguments or step definitions."""


# Ctrl+C sets this flag instead of raising inside Playwright's dispatcher,
# which leaves the connection unable to close the browser. The walk stops at
# the next check_interrupt(); a second Ctrl+C raises at once.
_interrupted = threading.Event()


def _on_sigint(signum, frame) -> None:
    if _interrupted.is_set():
        raise KeyboardInterrupt
    _interrupted.set()


def check_interrupt() -> None:
    if _interrupted.is_set():
        raise KeyboardInterrupt


# ---------------------------------------------------------------------------
# Steps
# ---------------------------------------------------------------------------

@dataclass
class Step:
    kind: str
    value: object = None
    name: str = ''
    frame: str = ''
    options: dict = field(default_factory=dict)


def parse_viewport(spec: str) -> tuple[str, int, int]:
    """'desktop', 'mobile' or 'WxH' -> (label, width, height)."""
    spec = spec.strip().lower()
    if spec in VIEWPORTS:
        width, height = VIEWPORTS[spec]
        return spec, width, height
    match = re.fullmatch(r'(\d+)x(\d+)', spec)
    if not match:
        raise UsageError(f"viewport must be desktop, mobile or WxH: {spec!r}")
    width, height = int(match.group(1)), int(match.group(2))
    if width < 200 or height < 200:
        raise UsageError(f"viewport too small: {spec!r}")
    return spec, width, height


def step_from_dict(item: object, index: int) -> Step:
    """Validate one JSON step: exactly one kind key plus name/frame/options."""
    where = f"step {index + 1}"
    if not isinstance(item, dict):
        raise UsageError(f"{where}: must be an object, got {type(item).__name__}")
    kinds = [k for k in item if k in STEP_KINDS]
    if len(kinds) != 1:
        raise UsageError(f"{where}: needs exactly one of {', '.join(STEP_KINDS)}; got {sorted(item)}")
    kind = kinds[0]
    extra = set(item) - {kind, 'name', 'frame', 'full_page'}
    if extra:
        raise UsageError(f"{where}: unknown keys {sorted(extra)}")
    frame = item.get('frame', '')
    if frame and frame not in FRAMES:
        raise UsageError(f"{where}: frame must be one of {', '.join(FRAMES)}")
    value = item[kind]
    options = {'full_page': bool(item.get('full_page', False))}

    if kind in ('goto', 'press', 'wait', 'search'):
        if not isinstance(value, str) or not value:
            raise UsageError(f"{where}: {kind} needs a non-empty string")
    elif kind == 'click':
        if isinstance(value, dict):
            if set(value) - {'text', 'selector'} or len(value) != 1:
                raise UsageError(f"{where}: click takes {{\"text\": ...}} or {{\"selector\": ...}}")
        elif not isinstance(value, str) or not value:
            raise UsageError(f"{where}: click needs a selector string or an object")
    elif kind == 'type':
        if isinstance(value, str):
            value = {'text': value}
        if not isinstance(value, dict) or 'text' not in value or set(value) - {'text', 'selector'}:
            raise UsageError(f"{where}: type takes a string or {{\"selector\": ..., \"text\": ...}}")
    elif kind == 'scroll':
        if isinstance(value, (int, float)) and not isinstance(value, bool):
            value = {'y': int(value)}
        if not isinstance(value, dict) or not ({'y', 'selector'} & set(value)):
            raise UsageError(f"{where}: scroll takes pixels or {{\"selector\": ...}}")
    elif kind == 'viewport':
        if isinstance(value, list) and len(value) == 2:
            value = f"{value[0]}x{value[1]}"
        if not isinstance(value, str):
            raise UsageError(f"{where}: viewport takes \"WxH\", desktop or mobile")
        parse_viewport(value)
    elif kind == 'toc':
        if value is None or value is True:
            value = ''
        if not isinstance(value, str):
            raise UsageError(f"{where}: toc takes an entry title or \"\"")
    elif kind == 'screenshot':
        if value is True or value is None:
            value = ''
        if not isinstance(value, str):
            raise UsageError(f"{where}: screenshot takes a name")

    name = item.get('name') or default_step_name(kind, value)
    return Step(kind=kind, value=value, name=slug(name), frame=frame, options=options)


def parse_cli_step(spec: str, index: int) -> Step:
    """'KIND[=VALUE]' -> Step. 'type=TEXT' types into the focused element."""
    kind, sep, value = spec.partition('=')
    kind = kind.strip()
    if kind not in STEP_KINDS:
        raise UsageError(f"--step {spec!r}: kind must be one of {', '.join(STEP_KINDS)}")
    if kind == 'scroll':
        try:
            parsed: object = int(value)
        except ValueError:
            parsed = {'selector': value}
    elif kind == 'click' and value.startswith('text='):
        parsed = {'text': value[len('text='):]}
    elif kind in ('menu', 'topic'):
        parsed = True
    elif not sep:
        parsed = '' if kind in ('toc', 'screenshot') else None
    else:
        parsed = value
    return step_from_dict({kind: parsed}, index)


def load_step_file(path: Path) -> list[Step]:
    try:
        data = json.loads(path.read_text(encoding='utf-8'))
    except (OSError, UnicodeDecodeError) as exc:
        raise UsageError(f"cannot read {path}: {exc}") from exc
    except json.JSONDecodeError as exc:
        raise UsageError(f"{path}: not JSON: {exc}") from exc
    if isinstance(data, dict) and 'steps' in data:
        data = data['steps']
    if not isinstance(data, list) or not data:
        raise UsageError(f"{path}: expected a non-empty list of steps")
    return [step_from_dict(item, i) for i, item in enumerate(data)]


def landmark_target(value: str) -> str:
    """A bare landmark ID becomes '#/<id>'; URLs and hashes pass through."""
    value = value.strip()
    if value.startswith('#') or '/' in value or '?' in value or value.endswith('.html'):
        return value
    return '#/' + value


def build_walk(step_file: Path | None, cli_steps: list[str], search: str | None,
               landmark: str | None) -> list[Step]:
    """Custom steps (file, then --step) replace the default walk. --search and
    --landmark add their steps to either."""
    steps: list[Step] = []
    if step_file is not None:
        steps.extend(load_step_file(step_file))
    for spec in cli_steps:
        steps.append(parse_cli_step(spec, len(steps)))
    if steps:
        if steps[0].kind != 'goto':
            steps.insert(0, Step(kind='goto', value='', name='entry'))
    else:
        steps = [
            Step(kind='goto', value='', name='entry'),
            Step(kind='toc', value='', name='toc'),
            Step(kind='topic', value=True, name='topic'),
        ]
    if search:
        steps.append(Step(kind='search', value=search, name='search'))
    if landmark:
        steps.append(Step(kind='goto', value=landmark_target(landmark), name='landmark'))
    return steps


def default_step_name(kind: str, value: object) -> str:
    if kind == 'goto':
        return 'entry' if not value else 'goto'
    if kind == 'toc' and value:
        return f"toc-{value}"
    if kind == 'screenshot' and value:
        return str(value)
    return kind


def slug(text: str) -> str:
    text = re.sub(r'[^\w.-]+', '-', str(text), flags=re.UNICODE).strip('-')
    return text[:60] or 'step'


# ---------------------------------------------------------------------------
# Target and server
# ---------------------------------------------------------------------------

@dataclass
class Target:
    root: Path | None      # folder to serve; None for a URL target
    entry: str             # entry path relative to root, or the full URL


def resolve_target(spec: str, entry: str | None) -> Target:
    if re.match(r'https?://', spec, re.IGNORECASE):
        return Target(root=None, entry=spec)
    path = Path(spec)
    if path.is_file():
        return Target(root=path.parent.resolve(), entry=entry or path.name)
    if not path.is_dir():
        raise UsageError(f"not a folder, file or http(s) URL: {spec}")
    if entry:
        if not (path / entry.split('#')[0].split('?')[0]).is_file():
            raise UsageError(f"entry {entry!r} not found in {path}")
        return Target(root=path.resolve(), entry=entry)
    for name in ENTRY_CANDIDATES:
        if (path / name).is_file():
            return Target(root=path.resolve(), entry=name)
    pages = sorted(p.name for p in path.glob('*.html'))
    if not pages:
        raise UsageError(f"no .html entry page in {path}")
    return Target(root=path.resolve(), entry=pages[0])


class _QuietHandler(http.server.SimpleHTTPRequestHandler):
    def log_message(self, format, *args):  # noqa: A002 - signature from base class
        debug_log('http: ' + (format % args))


@contextlib.contextmanager
def serve_folder(root: Path):
    """Serve `root` on 127.0.0.1 and a free port; yield the base URL.

    The server runs on a daemon thread in this process, so it cannot outlive
    the run; the finally block stops it on every exit path."""
    handler = functools.partial(_QuietHandler, directory=str(root))
    server = http.server.ThreadingHTTPServer(('127.0.0.1', 0), handler)
    server.daemon_threads = True
    thread = threading.Thread(target=server.serve_forever, name='look-around-http', daemon=True)
    thread.start()
    port = server.server_address[1]
    debug_log(f"serving {root} on 127.0.0.1:{port}")
    try:
        yield f"http://127.0.0.1:{port}/"
    finally:
        server.shutdown()
        server.server_close()
        thread.join(timeout=5)
        debug_log(f"stopped server on port {port}")


@contextlib.contextmanager
def site(target: Target):
    """Yield the entry URL, serving the folder when the target is one."""
    if target.root is None:
        yield target.entry
        return
    with serve_folder(target.root) as base:
        yield base + urllib.parse.quote(target.entry, safe='/#?=&%')


def resolve_goto(value: str, entry_url: str) -> str:
    """'' -> entry; '#...' -> entry page + hash; else relative to the entry."""
    if not value:
        return entry_url
    if re.match(r'https?://', value, re.IGNORECASE):
        return value
    if value.startswith('#'):
        return entry_url.split('#')[0] + value
    return urllib.parse.urljoin(entry_url, value)


# ---------------------------------------------------------------------------
# Browser
# ---------------------------------------------------------------------------

class EventLog:
    """Console, page and network errors, attributed to the running step."""

    def __init__(self) -> None:
        self.events: list[dict] = []
        self.pending: set = set()

    def attach(self, page) -> None:
        page.on('console', self._on_console)
        page.on('pageerror', self._on_pageerror)
        page.on('requestfailed', self._on_requestfailed)
        page.on('response', self._on_response)
        page.on('request', lambda req: self.pending.add(req))
        page.on('requestfinished', lambda req: self.pending.discard(req))

    def mark(self) -> int:
        return len(self.events)

    def since(self, mark: int) -> list[dict]:
        return self.events[mark:]

    def _on_console(self, msg) -> None:
        if msg.type in ('error', 'warning'):
            loc = msg.location or {}
            self.events.append({'type': f"console-{msg.type}", 'text': msg.text,
                                'url': loc.get('url', '')})

    def _on_pageerror(self, exc) -> None:
        self.events.append({'type': 'pageerror', 'text': str(exc)})

    def _on_requestfailed(self, req) -> None:
        self.pending.discard(req)
        if req.url.startswith(_IGNORED_URL_PREFIXES):
            return
        failure = req.failure or 'failed'
        # A navigation that replaces a still-loading page aborts its requests.
        if 'ERR_ABORTED' in failure:
            return
        self.events.append({'type': 'requestfailed', 'text': failure, 'url': req.url})

    def _on_response(self, resp) -> None:
        if resp.status >= 400 and not resp.url.startswith(_IGNORED_URL_PREFIXES):
            self.events.append({'type': 'http', 'text': f"HTTP {resp.status}", 'url': resp.url})


def runtime_state(page) -> dict:
    return page.evaluate(STATE_SCRIPT)


def settle(page, log: EventLog, timeout_ms: int, expect: str | None = None,
           baseline: dict | None = None) -> None:
    """Wait until Reverb is idle: first page rendered (preload gone), no page
    loading, the expected runtime message (if any) received, no requests in
    flight, no finite animations running, fonts loaded, and no runtime
    messages for QUIET_MS."""
    deadline = time.monotonic() + timeout_ms / 1000
    baseline = baseline or {}
    while True:
        state = runtime_state(page)
        waiting = []
        if state['shell'] and state['preload']:
            waiting.append("Reverb never finished loading: 'preload' is still on body#connect_body")
        if state['pageLoading']:
            waiting.append('#page_loading is still showing')
        if expect and state['actions'].get(expect, 0) <= baseline.get(expect, 0):
            waiting.append(f"no {expect} message from the runtime")
        if log.pending:
            waiting.append(f"{len(log.pending)} request(s) in flight")
        if state['animations']:
            waiting.append(f"{state['animations']} animation(s) running")
        if state['quietMs'] < QUIET_MS:
            waiting.append('runtime messages still arriving')
        if not waiting:
            break
        check_interrupt()
        if time.monotonic() > deadline:
            raise StepError('; '.join(waiting))
        page.wait_for_timeout(POLL_MS)
    for frame in page.frames:
        try:
            frame.evaluate('() => document.fonts ? document.fonts.ready.then(() => true) : true')
        except PlaywrightError:
            pass


def menu_is_open(page) -> bool | None:
    return page.evaluate(MENU_OPEN_SCRIPT)


def ensure_menu_open(page, log: EventLog, timeout_ms: int) -> None:
    if menu_is_open(page) is False:
        button = page.locator('.ww_behavior_menu').first
        if not button.is_visible():
            raise StepError('the menu is collapsed and the menu button is not visible')
        button.click()
        settle(page, log, timeout_ms)
        if not menu_is_open(page):
            raise StepError('the menu did not open')


def scope(page, step: Step):
    if step.frame:
        return page.frame_locator(FRAMES[step.frame])
    return page


def run_step(page, step: Step, entry_url: str, log: EventLog, timeout_ms: int) -> str:
    """Run one step and wait for the runtime to settle. Returns a detail line."""
    before = runtime_state(page)['actions'] if page.url.startswith('http') else {}
    expect = None
    detail = ''
    where = scope(page, step)

    if step.kind == 'goto':
        url = resolve_goto(str(step.value), entry_url)
        current = page.url.split('#')[0]
        if current == url.split('#')[0]:
            # Same document: a plain goto would only change the hash. Load it fresh
            # so the landmark/CSH URL is handled as an incoming link.
            page.goto('about:blank')
        before = {}
        page.goto(url, wait_until='load', timeout=timeout_ms)
        # Without scheme and host, so the served port doesn't vary the summary.
        parts = urllib.parse.urlsplit(url)
        detail = urllib.parse.urlunsplit(('', '', parts.path, parts.query, parts.fragment))
    elif step.kind == 'click':
        value = step.value
        if isinstance(value, dict) and 'text' in value:
            locator = where.get_by_text(value['text'], exact=True)
        else:
            locator = where.locator(value['selector'] if isinstance(value, dict) else value)
        # The first visible match: the same text is often also in a hidden TOC or menu.
        locator.filter(visible=True).first.click(timeout=timeout_ms)
    elif step.kind == 'type':
        if 'selector' in step.value:
            where.locator(step.value['selector']).first.fill(step.value['text'], timeout=timeout_ms)
        else:
            page.keyboard.type(step.value['text'])
    elif step.kind == 'press':
        page.keyboard.press(step.value)
    elif step.kind == 'wait':
        where.locator(step.value).filter(visible=True).first.wait_for(timeout=timeout_ms)
    elif step.kind == 'scroll':
        if 'selector' in step.value:
            where.locator(step.value['selector']).first.scroll_into_view_if_needed(timeout=timeout_ms)
        else:
            # connect.js sizes #page_iframe to its content and scrolls the shell
            # window, so pixel scrolls go to the shell unless a frame is named.
            frame = page.main_frame
            if step.frame:
                frame = page.locator(FRAMES[step.frame]).element_handle(timeout=timeout_ms).content_frame()
            frame.evaluate('y => window.scrollBy(0, y)', step.value['y'])
    elif step.kind == 'viewport':
        _, width, height = parse_viewport(step.value)
        page.set_viewport_size({'width': width, 'height': height})
    elif step.kind == 'menu':
        ensure_menu_open(page, log, timeout_ms)
    elif step.kind == 'toc':
        ensure_menu_open(page, log, timeout_ms)
        if step.value:
            link = page.locator('#toc a.ww_skin_toc_entry_title').filter(
                has_text=re.compile('^' + re.escape(step.value) + '$')).first
            if link.count() == 0:
                raise StepError(f"no TOC entry titled {step.value!r}")
            if link.is_visible():
                link.click(timeout=timeout_ms)
            else:
                # Inside a collapsed folder: the runtime's own click handler opens
                # the page and syncs the TOC to it.
                link.evaluate('a => a.click()')
            expect = 'page_load_complete'
            detail = step.value
        else:
            toggle = page.locator(
                '#toc .ww_skin_toc_folder .ww_skin_toc_dropdown_closed').filter(visible=True).first
            if toggle.count() == 0:
                raise StepError('no collapsed TOC folder to expand')
            detail = toggle.locator('xpath=../..').locator('a').first.inner_text()
            toggle.click(timeout=timeout_ms)
    elif step.kind == 'topic':
        ensure_menu_open(page, log, timeout_ms)
        links = page.locator('#toc a.ww_skin_toc_entry_title').filter(visible=True)
        selected = links.evaluate_all(
            "links => links.findIndex(a => a.parentNode.classList.contains('ww_skin_toc_entry_selected'))")
        if selected + 1 >= links.count():
            raise StepError('no TOC entry after the current one')
        link = links.nth(selected + 1)
        detail = link.inner_text().strip()
        link.click(timeout=timeout_ms)
        expect = 'page_load_complete'
    elif step.kind == 'search':
        box = page.locator('#search_input')
        if not box.is_visible():
            button = page.locator('.ww_behavior_search').filter(visible=True).first
            if button.count() == 0:
                raise StepError('no visible search box or search button')
            button.click(timeout=timeout_ms)
            settle(page, log, timeout_ms)
            before = runtime_state(page)['actions']
        box.fill(step.value, timeout=timeout_ms)
        box.press('Enter')
        expect = 'search_complete'
        detail = step.value
    elif step.kind == 'screenshot':
        pass

    settle(page, log, timeout_ms, expect=expect, baseline=before)
    # connect.js shows not-found.html for a missing page or landmark; the load
    # still completes, so flag it here.
    shown = page.evaluate("() => { var f = document.getElementById('page_iframe');"
                          " return f && f.offsetParent !== null ? f.src : ''; }")
    if shown and urllib.parse.urlsplit(shown).path.endswith('/not-found.html'):
        log.events.append({'type': 'not-found', 'text': 'the page shown is not-found.html',
                           'url': shown})
    return detail


@contextlib.contextmanager
def browser_page(width: int, height: int, log: EventLog):
    """A fresh headless Chromium page with fixed, comparable rendering."""
    if sync_playwright is None:
        raise UsageError('playwright is not installed '
                         '(run: pip install playwright && playwright install chromium)')
    with sync_playwright() as pw:
        browser = pw.chromium.launch(headless=True)
        try:
            context = browser.new_context(
                viewport={'width': width, 'height': height},
                device_scale_factor=1,
                reduced_motion='reduce',
                color_scheme='light',
                locale='en-US',
                timezone_id='UTC',
                service_workers='block',
            )
            context.add_init_script(INIT_SCRIPT)
            page = context.new_page()
            log.attach(page)
            yield page
        finally:
            try:
                browser.close()
            except PlaywrightError:
                # Ctrl+C also stops the Playwright driver; the browser goes with it.
                pass


def capture(page, path: Path, full_page: bool = False) -> None:
    # Park the pointer off the page so the last click leaves no hover styling.
    page.mouse.move(-1, -1)
    page.screenshot(path=str(path), full_page=full_page, animations='disabled', caret='hide')


def _indent(snapshot: str) -> str:
    return '\n'.join('  ' + line for line in snapshot.splitlines()) or '  []'


def outline(page, timeout_ms: int) -> str:
    """The ARIA snapshot of the shell and of each visible Reverb frame, as YAML.

    A locator's aria_snapshot() shows an iframe as a bare '- iframe', so the
    topic (#page_iframe) and search results (#search_iframe) get their own keys.
    Hidden elements (display:none, aria-hidden) are left out, which is what
    makes a missing TOC, menu or pane show up here."""
    parts = ['# ARIA outline: shell, then each visible frame', 'shell:',
             _indent(page.locator('body').aria_snapshot(timeout=timeout_ms))]
    for key, selector in FRAMES.items():
        frame_el = page.locator(selector)
        if frame_el.count() == 0 or not frame_el.first.is_visible():
            continue
        # The frame's own URL: page.js navigates inside the frame, so the src
        # attribute keeps the first page.
        frame = frame_el.first.element_handle(timeout=timeout_ms).content_frame()
        src_path = urllib.parse.urlsplit(frame.url if frame else '').path.lstrip('/')
        parts.append(f"# {selector}: {urllib.parse.unquote(src_path)}")
        try:
            snap = page.frame_locator(selector).locator('body').aria_snapshot(timeout=5_000)
            parts.extend([f"{key}:", _indent(snap)])
        except PlaywrightError as exc:
            parts.append(f"{key}: null  # snapshot failed: {str(exc).strip().splitlines()[0]}")
    return '\n'.join(parts) + '\n'


def walk(entry_url: str, steps: list[Step], label: str, width: int, height: int,
         out_dir: Path, timeout_ms: int) -> dict:
    """Run every step at one viewport. Stops at the first step that fails."""
    shots = out_dir / label
    shots.mkdir(parents=True, exist_ok=True)
    log = EventLog()
    results: list[dict] = []
    with browser_page(width, height, log) as page:
        for number, step in enumerate(steps, start=1):
            check_interrupt()
            mark = log.mark()
            started = time.monotonic()
            record = {'number': number, 'name': step.name, 'kind': step.kind,
                      'value': step.value, 'ok': True, 'detail': '', 'error': ''}
            try:
                record['detail'] = run_step(page, step, entry_url, log, timeout_ms)
            except (StepError, PlaywrightError) as exc:
                record['ok'] = False
                record['error'] = str(exc).strip().splitlines()[0]
            # A real Ctrl+C also stops the Playwright driver, which fails the step.
            check_interrupt()
            record['seconds'] = round(time.monotonic() - started, 2)
            shot = shots / f"{number:02d}-{step.name}.png"
            aria = shots / f"{number:02d}-{step.name}.aria.yml"
            record['screenshot'] = record['outline'] = ''
            try:
                capture(page, shot, full_page=step.options.get('full_page', False))
                record['screenshot'] = shot.relative_to(out_dir).as_posix()
                # Same settled state as the screenshot: nothing runs in between.
                aria.write_text(outline(page, timeout_ms), encoding='utf-8')
                record['outline'] = aria.relative_to(out_dir).as_posix()
            except PlaywrightError as exc:
                what = 'outline' if record['screenshot'] else 'screenshot'
                record['error'] = record['error'] or f"{what} failed: {exc}"
                record['ok'] = False
            record['url'] = page.url
            record['events'] = log.since(mark)
            results.append(record)
            status = 'ok' if record['ok'] else f"FAILED: {record['error']}"
            info_log(f"{label} {number:02d} {step.name}: {status} "
                     f"({len(record['events'])} event(s))")
            if not record['ok']:
                break
    return {'viewport': label, 'width': width, 'height': height, 'steps': results,
            'ok': all(r['ok'] for r in results) and len(results) == len(steps)}


def write_summary(out_dir: Path, target: str, runs: list[dict]) -> None:
    summary = {'target': target, 'ok': all(r['ok'] for r in runs), 'viewports': runs}
    (out_dir / 'summary.json').write_text(json.dumps(summary, indent=2, ensure_ascii=False),
                                          encoding='utf-8')
    lines = [f"# Look-around: {target}", '']
    for run in runs:
        lines.append(f"## {run['viewport']} ({run['width']}x{run['height']})")
        lines.append('')
        lines.append('| # | Step | Result | Events | Outline | Screenshot |')
        lines.append('|---|------|--------|--------|---------|------------|')
        for rec in run['steps']:
            result = 'ok' if rec['ok'] else 'FAILED: ' + rec['error'].replace('|', '\\|')
            what = rec['name'] + (f" ({rec['detail']})" if rec['detail'] else '')
            lines.append(f"| {rec['number']} | {what.replace('|', '/')} | {result} | "
                         f"{len(rec['events'])} | {rec['outline']} | {rec['screenshot']} |")
        lines.append('')
        for rec in run['steps']:
            if rec['events']:
                lines.append(f"**{rec['number']:02d} {rec['name']}**")
                lines.append('')
                for ev in rec['events']:
                    where = f" ({ev['url']})" if ev.get('url') else ''
                    lines.append(f"- {ev['type']}: {ev['text']}{where}")
                lines.append('')
    (out_dir / 'summary.md').write_text('\n'.join(lines), encoding='utf-8')


# ---------------------------------------------------------------------------
# Load test
# ---------------------------------------------------------------------------

def format_settings_mismatches(settings: dict, components: dict) -> list[str]:
    """Compare *-generate and toc-initial-state settings with what rendered."""
    mismatches = []
    for key, comp, label in (('toolbar-generate', 'toolbar', 'toolbar'),
                             ('header-generate', 'header', 'header'),
                             ('footer-generate', 'footer', 'footer'),
                             ('toc-generate', 'toc', 'TOC')):
        present = bool(components.get(comp, {}).get('present'))
        if settings.get(key) == 'false' and present:
            mismatches.append(f"{key}=false but {label} exists in DOM")
        elif settings.get(key) == 'true' and not present:
            mismatches.append(f"{key}=true but {label} missing from DOM")
    toc = components.get('toc', {})
    if toc.get('present'):
        state = settings.get('toc-initial-state')
        if state == 'expanded' and not toc.get('expanded'):
            mismatches.append('toc-initial-state=expanded but TOC is collapsed')
        elif state == 'collapsed' and toc.get('expanded'):
            mismatches.append('toc-initial-state=collapsed but TOC is expanded')
    return mismatches


def load_test(entry_url: str, settings: dict, screenshot: Path | None, timeout_ms: int) -> dict:
    """Load the entry page once. Pass = 'preload' removed from body#connect_body."""
    log = EventLog()
    result = {'url': entry_url, 'success': False, 'preloadCleared': False, 'loadTime': 0,
              'parcelsLoadedAll': None, 'diagnostics': {}, 'errors': [], 'warnings': [],
              'components': {}, 'formatSettingsMismatches': []}
    width, height = VIEWPORTS['desktop']
    with browser_page(width, height, log) as page:
        started = time.monotonic()
        try:
            page.goto(entry_url, wait_until='domcontentloaded', timeout=timeout_ms)
            page.wait_for_function(
                "() => document.body && document.body.id === 'connect_body' && "
                "!document.body.classList.contains('preload')", timeout=timeout_ms)
        except PlaywrightError as exc:
            result['errors'].append({'message': 'Reverb never finished loading: '
                                     + str(exc).strip().splitlines()[0]})
        check_interrupt()
        result['loadTime'] = int((time.monotonic() - started) * 1000)
        try:
            diag = page.evaluate(DIAGNOSTICS_SCRIPT)
            result['diagnostics'] = diag
            result['parcelsLoadedAll'] = diag['parcelsLoadedAll']
            if diag['bodyId'] != 'connect_body':
                result['warnings'].append({'message': "Entry page is not a Reverb shell "
                                           "(body#connect_body not found)",
                                           'details': {'bodyId': diag['bodyId']}})
            else:
                result['preloadCleared'] = diag['hasPreloadClass'] is False
            result['components'] = page.evaluate(COMPONENTS_SCRIPT)
        except PlaywrightError as exc:
            result['errors'].append({'message': f"cannot read the page: {exc}"})
        if screenshot is not None:
            screenshot.parent.mkdir(parents=True, exist_ok=True)
            capture(page, screenshot)
    for ev in log.events:
        target = result['warnings'] if ev['type'] == 'console-warning' else result['errors']
        target.append({'message': f"{ev['type']}: {ev['text']}",
                       'details': {'url': ev['url']} if ev.get('url') else None})
    result['formatSettingsMismatches'] = format_settings_mismatches(settings, result['components'])
    result['success'] = result['preloadCleared']
    result['reverbLoaded'] = result['preloadCleared']
    result['errorCount'] = len(result['errors'])
    result['warningCount'] = len(result['warnings'])
    return result


# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------

def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description='Walk a Reverb 2.0 site headless, screenshot each step, and list '
                    'the errors seen at each step.')
    parser.add_argument('target', help='Output folder, an entry .html in it, or an http(s) URL')
    parser.add_argument('--entry', help='Entry page inside the folder (default index.html, '
                                        'then splash.html)')
    parser.add_argument('--out', help='Folder for screenshots and summary '
                                      '(default ./look-around-<timestamp>)')
    parser.add_argument('--steps', help='JSON file: a list of steps')
    parser.add_argument('--step', action='append', default=[], metavar='KIND[=VALUE]',
                        help='A step; repeat for more. Replaces the default walk.')
    parser.add_argument('--search', help='Add a search for this term')
    parser.add_argument('--landmark', help="Add a visit to a landmark ID, '#/<id>', or a "
                                           'CSH/relative URL')
    parser.add_argument('--viewport', action='append', default=[],
                        help='desktop (1366x900), mobile (390x844) or WxH; repeat '
                             '(default: desktop and mobile)')
    parser.add_argument('--timeout', type=int, default=DEFAULT_TIMEOUT_MS,
                        help=f'Per-step timeout in ms (default {DEFAULT_TIMEOUT_MS})')
    parser.add_argument('--load-test', action='store_true',
                        help='Only load the entry page and print the load-test JSON')
    parser.add_argument('--format-settings', default='{}',
                        help='--load-test: JSON object of format settings to compare')
    parser.add_argument('--screenshot', help='--load-test: save a screenshot here')
    return parser


def main(argv: list[str] | None = None) -> int:
    ensure_utf8()
    args = build_parser().parse_args(argv)
    _interrupted.clear()
    previous = signal.signal(signal.SIGINT, _on_sigint)
    try:
        return run(args)
    finally:
        signal.signal(signal.SIGINT, previous)


def run(args: argparse.Namespace) -> int:
    try:
        target = resolve_target(args.target, args.entry)
        if args.load_test:
            settings = json.loads(args.format_settings)
            if not isinstance(settings, dict):
                raise UsageError('--format-settings must be a JSON object')
            with site(target) as entry_url:
                result = load_test(entry_url, settings,
                                   Path(args.screenshot) if args.screenshot else None,
                                   args.timeout)
            print(json.dumps(result, indent=2, ensure_ascii=False))
            return EXIT_OK if result['success'] else EXIT_STEP_FAILED

        steps = build_walk(Path(args.steps) if args.steps else None, args.step,
                           args.search, args.landmark)
        viewports = [parse_viewport(v) for v in (args.viewport or DEFAULT_VIEWPORTS)]
        out_dir = Path(args.out or time.strftime('look-around-%Y%m%d-%H%M%S'))
        out_dir.mkdir(parents=True, exist_ok=True)
        runs = []
        with site(target) as entry_url:
            for label, width, height in viewports:
                runs.append(walk(entry_url, steps, label, width, height, out_dir, args.timeout))
        write_summary(out_dir, args.target, runs)
    except json.JSONDecodeError as exc:
        error_log(f"--format-settings is not JSON: {exc}")
        return EXIT_CANNOT_RUN
    except UsageError as exc:
        error_log(str(exc))
        return EXIT_CANNOT_RUN
    except PlaywrightError as exc:
        # Steps catch their own errors, so this is the browser failing to start.
        error_log(f"browser: {str(exc).strip().splitlines()[0]}")
        return EXIT_CANNOT_RUN
    except KeyboardInterrupt:
        error_log('interrupted; server and browser stopped')
        return 130

    ok = all(r['ok'] for r in runs)
    print(str((out_dir / 'summary.md').resolve()))
    if not ok:
        error_log('a step failed; see summary.md')
    return EXIT_OK if ok else EXIT_STEP_FAILED


if __name__ == '__main__':
    sys.exit(main())
