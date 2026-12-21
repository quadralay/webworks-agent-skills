#!/usr/bin/env python3
"""
verify-look-around.py

Standalone verifier for look-around.py. Runs every scenario and prints
PASS/FAIL lines. Exits 0 only when every scenario passes.

Usage:
    python verify-look-around.py

Three layers:
  - Step parsing: JSON steps, --step strings, the default walk, and target and
    URL resolution, through the script's own functions.
  - Server lifecycle: serve_folder() serves the fixture site on 127.0.0.1 and
    stops on normal exit, on an exception, and on Ctrl+C (KeyboardInterrupt).
  - CLI runs against `tests/fixtures/look-around/` in headless Chromium. They
    need Playwright (pip install playwright && playwright install chromium) and
    print SKIP without it.
"""

import sys

# Fail clearly on an old interpreter before any import or annotation that
# needs a newer one (PEP 585 hints raise TypeError on 3.8, PEP 604 on 3.9).
if sys.version_info < (3, 10):
    sys.exit('This tool requires Python 3.10 or later; found Python '
             + sys.version.split()[0]
             + '. On Windows, run it with the Python launcher: py -3 '
             + ' '.join(sys.argv))

import importlib.util
import json
import os
import socket
import subprocess
import tempfile
import threading
import urllib.request
from pathlib import Path

THIS_DIR = Path(__file__).resolve().parent
SKILL_DIR = THIS_DIR.parent
SCRIPT_PATH = SKILL_DIR / 'scripts' / 'look-around.py'
FIXTURE = THIS_DIR / 'fixtures' / 'look-around'


def _load_module():
    """Import look-around.py despite the dash in its filename."""
    spec = importlib.util.spec_from_file_location('look_around', SCRIPT_PATH)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


la = _load_module()
RED, GREEN, YELLOW, NC = la.RED, la.GREEN, la.YELLOW, la.NC

_results: list[tuple[str, bool]] = []


def check(name: str, condition: bool, detail: str = '') -> None:
    _results.append((name, bool(condition)))
    if condition:
        print(f"{GREEN}PASS:{NC} {name}")
    else:
        print(f"{RED}FAIL:{NC} {name}" + (f" — {detail}" if detail else ''))


def raises_usage(fn, *args) -> bool:
    try:
        fn(*args)
    except la.UsageError:
        return True
    return False


def run_cli(*cli_args: str) -> subprocess.CompletedProcess:
    return subprocess.run(
        [sys.executable, str(SCRIPT_PATH), *cli_args],
        capture_output=True, encoding='utf-8', errors='replace',
        env=dict(os.environ, PYTHONUTF8='1'),
    )


# ---------------------------------------------------------------------------
# Step parsing
# ---------------------------------------------------------------------------

def test_viewports() -> None:
    check('viewport desktop is 1366x900', la.parse_viewport('desktop') == ('desktop', 1366, 900))
    check('viewport mobile is 390x844', la.parse_viewport('Mobile') == ('mobile', 390, 844))
    check('viewport WxH parses', la.parse_viewport('1024x768') == ('1024x768', 1024, 768))
    check('viewport rejects junk', raises_usage(la.parse_viewport, 'tablet'))
    check('viewport rejects tiny sizes', raises_usage(la.parse_viewport, '10x10'))


def test_json_steps() -> None:
    s = la.step_from_dict({'click': {'text': 'Install'}, 'name': 'open install'}, 0)
    check('click by text', s.kind == 'click' and s.value == {'text': 'Install'} and s.name == 'open-install')
    s = la.step_from_dict({'type': 'hello'}, 0)
    check('type string means the focused element', s.value == {'text': 'hello'})
    s = la.step_from_dict({'scroll': 600, 'frame': 'page'}, 0)
    check('scroll pixels', s.value == {'y': 600} and s.frame == 'page')
    s = la.step_from_dict({'viewport': [390, 844]}, 0)
    check('viewport as a pair', s.value == '390x844')
    s = la.step_from_dict({'screenshot': 'after', 'full_page': True}, 0)
    check('screenshot name and full_page', s.name == 'after' and s.options['full_page'] is True)
    s = la.step_from_dict({'toc': None}, 0)
    check('toc without a title expands a folder', s.value == '' and s.name == 'toc')
    check('two kinds in one step rejected', raises_usage(la.step_from_dict, {'goto': 'a', 'click': 'b'}, 0))
    check('unknown key rejected', raises_usage(la.step_from_dict, {'goto': 'a', 'when': 1}, 0))
    check('unknown frame rejected', raises_usage(la.step_from_dict, {'click': 'a', 'frame': 'popup'}, 0))
    check('click with text and selector rejected',
          raises_usage(la.step_from_dict, {'click': {'text': 'a', 'selector': 'b'}}, 0))
    check('empty goto rejected', raises_usage(la.step_from_dict, {'goto': ''}, 0))
    check('scroll string rejected', raises_usage(la.step_from_dict, {'scroll': 'down'}, 0))
    check('non-object step rejected', raises_usage(la.step_from_dict, 'goto', 0))


def test_cli_steps() -> None:
    s = la.parse_cli_step('click=text=Topic Two', 0)
    check('--step click=text= clicks by text', s.value == {'text': 'Topic Two'})
    s = la.parse_cli_step('click=#toc a', 0)
    check('--step click= takes a selector', s.value == '#toc a')
    check('--step scroll=600', la.parse_cli_step('scroll=600', 0).value == {'y': 600})
    check('--step scroll=<selector>', la.parse_cli_step('scroll=#footer', 0).value == {'selector': '#footer'})
    check('--step type=TEXT', la.parse_cli_step('type=abc', 0).value == {'text': 'abc'})
    check('--step goto keeps = in the URL',
          la.parse_cli_step('goto=index.html?a=b#/x', 0).value == 'index.html?a=b#/x')
    check('--step menu', la.parse_cli_step('menu', 0).kind == 'menu')
    check('--step toc', la.parse_cli_step('toc', 0).value == '')
    check('--step unknown kind rejected', raises_usage(la.parse_cli_step, 'hover=#x', 0))
    check('--step goto without a value rejected', raises_usage(la.parse_cli_step, 'goto', 0))


def test_step_file() -> None:
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp) / 'steps.json'
        path.write_text(json.dumps([{'goto': '#/x'}, {'wait': '#toc'}]), encoding='utf-8')
        check('step file: a list', [s.kind for s in la.load_step_file(path)] == ['goto', 'wait'])
        path.write_text(json.dumps({'steps': [{'menu': True}]}), encoding='utf-8')
        check('step file: {"steps": [...]}', la.load_step_file(path)[0].kind == 'menu')
        path.write_text('[]', encoding='utf-8')
        check('step file: empty list rejected', raises_usage(la.load_step_file, path))
        path.write_text('{not json', encoding='utf-8')
        check('step file: bad JSON rejected', raises_usage(la.load_step_file, path))
        check('step file: missing file rejected', raises_usage(la.load_step_file, Path(tmp) / 'no.json'))


def test_walk_building() -> None:
    walk = la.build_walk(None, [], None, None)
    check('default walk: entry, toc, topic', [s.name for s in walk] == ['entry', 'toc', 'topic'])
    walk = la.build_walk(None, [], 'install', 'abc123')
    check('default walk adds search and landmark',
          [s.name for s in walk] == ['entry', 'toc', 'topic', 'search', 'landmark']
          and walk[3].value == 'install' and walk[4].value == '#/abc123')
    walk = la.build_walk(None, ['menu', 'screenshot=menu-open'], None, None)
    check('custom steps replace the default walk and start at the entry page',
          [s.kind for s in walk] == ['goto', 'menu', 'screenshot'] and walk[2].name == 'menu-open')
    check('landmark ID becomes #/<id>', la.landmark_target('68cc4428') == '#/68cc4428')
    check('landmark hash passes through', la.landmark_target('#/x') == '#/x')
    check('CSH URL passes through', la.landmark_target('index.html#context/a/b') == 'index.html#context/a/b')


def test_targets() -> None:
    entry = 'http://127.0.0.1:1234/index.html'
    check('goto "" is the entry', la.resolve_goto('', entry) == entry)
    check('goto #hash is on the entry page', la.resolve_goto('#/x', entry + '#/y') == entry + '#/x')
    check('goto path is relative to the site',
          la.resolve_goto('Reverb%20Basic/a.html', entry) == 'http://127.0.0.1:1234/Reverb%20Basic/a.html')
    check('goto absolute URL kept', la.resolve_goto('https://e.com/x', entry) == 'https://e.com/x')

    t = la.resolve_target(str(FIXTURE), None)
    check('folder target serves the folder from index.html', t.root == FIXTURE.resolve() and t.entry == 'index.html')
    t = la.resolve_target(str(FIXTURE / 'stuck.html'), None)
    check('file target serves its folder', t.root == FIXTURE.resolve() and t.entry == 'stuck.html')
    t = la.resolve_target('https://example.com/help/index.html', None)
    check('URL target is not served', t.root is None and t.entry == 'https://example.com/help/index.html')
    check('missing folder rejected', raises_usage(la.resolve_target, str(FIXTURE / 'nope'), None))
    check('missing --entry rejected', raises_usage(la.resolve_target, str(FIXTURE), 'nope.html'))
    with tempfile.TemporaryDirectory() as tmp:
        check('folder without .html rejected', raises_usage(la.resolve_target, tmp, None))


def test_format_settings() -> None:
    comps = {'toolbar': {'present': True}, 'header': {'present': False},
             'footer': {'present': False}, 'toc': {'present': True, 'expanded': False}}
    found = la.format_settings_mismatches(
        {'toolbar-generate': 'false', 'header-generate': 'true', 'toc-initial-state': 'expanded'}, comps)
    check('format settings mismatches reported', found == [
        'toolbar-generate=false but toolbar exists in DOM',
        'header-generate=true but header missing from DOM',
        'toc-initial-state=expanded but TOC is collapsed'], str(found))
    check('matching format settings pass', la.format_settings_mismatches({'toc-generate': 'true'}, comps) == [])


# ---------------------------------------------------------------------------
# Server lifecycle
# ---------------------------------------------------------------------------

def port_open(port: int) -> bool:
    with socket.socket() as s:
        s.settimeout(0.5)
        return s.connect_ex(('127.0.0.1', port)) == 0


def server_threads() -> int:
    return sum(1 for t in threading.enumerate() if t.name == 'look-around-http')


def test_server() -> None:
    with la.serve_folder(FIXTURE) as base:
        port = int(base.rstrip('/').rsplit(':', 1)[1])
        check('server binds 127.0.0.1', base.startswith('http://127.0.0.1:'))
        with urllib.request.urlopen(base + 'index.html', timeout=5) as resp:
            body = resp.read().decode('utf-8')
        check('server serves the fixture', resp.status == 200 and 'connect_body' in body)
    check('server stopped after the run', not port_open(port) and server_threads() == 0)

    for exc_type in (RuntimeError, KeyboardInterrupt):
        port = 0
        try:
            with la.serve_folder(FIXTURE) as base:
                port = int(base.rstrip('/').rsplit(':', 1)[1])
                raise exc_type('stop')
        except exc_type:
            pass
        check(f"server stopped after {exc_type.__name__}",
              port != 0 and not port_open(port) and server_threads() == 0)

    with la.site(la.Target(root=None, entry='https://example.com/x/index.html')) as url:
        check('URL target starts no server', url == 'https://example.com/x/index.html' and server_threads() == 0)


# ---------------------------------------------------------------------------
# CLI runs in headless Chromium
# ---------------------------------------------------------------------------

def test_cli() -> None:
    proc = run_cli(str(FIXTURE / 'nope'))
    check('CLI: missing folder exits 2', proc.returncode == 2, proc.stderr)
    proc = run_cli(str(FIXTURE), '--step', 'hover=#x')
    check('CLI: bad step exits 2', proc.returncode == 2, proc.stderr)

    if la.sync_playwright is None:
        print(f"{YELLOW}SKIP:{NC} browser runs (playwright not installed)")
        return

    with tempfile.TemporaryDirectory() as tmp:
        out = Path(tmp) / 'walk'
        proc = run_cli(str(FIXTURE), '--out', str(out), '--search', 'alpha', '--landmark', 'nope')
        check('CLI: default walk exits 0', proc.returncode == 0, proc.stderr[-800:])
        summary = json.loads((out / 'summary.json').read_text(encoding='utf-8'))
        names = [[s['name'] for s in v['steps']] for v in summary['viewports']]
        check('CLI: desktop and mobile, five steps each',
              [v['viewport'] for v in summary['viewports']] == ['desktop', 'mobile']
              and names == [['entry', 'toc', 'topic', 'search', 'landmark']] * 2, str(names))
        shots = sorted(p.relative_to(out).as_posix() for p in out.rglob('*.png'))
        check('CLI: one numbered PNG per step per viewport',
              len(shots) == 10 and shots[0] == 'desktop/01-entry.png' and shots[-1] == 'mobile/05-landmark.png',
              str(shots))
        outlines = sorted(p.relative_to(out).as_posix() for p in out.rglob('*.aria.yml'))
        check('CLI: an outline next to each PNG',
              outlines == [s[:-len('.png')] + '.aria.yml' for s in shots], str(outlines))
        check('CLI: summary.json lists each step\'s outline',
              [s['outline'] for v in summary['viewports'] for s in v['steps']] == outlines)
        for viewport in summary['viewports']:
            label = viewport['viewport']
            entry = (out / label / '01-entry.aria.yml').read_text(encoding='utf-8')
            toc = (out / label / '02-toc.aria.yml').read_text(encoding='utf-8')
            topic = (out / label / '03-topic.aria.yml').read_text(encoding='utf-8')
            shell, _, page = topic.partition('\npage:\n')
            # Hidden elements are left out: Topic Two is in a collapsed folder
            # at entry, and the narrow layout starts with the menu hidden.
            visible_at_entry = ['Topic One'] if label == 'desktop' else []
            check(f"CLI {label}: entry outline lists only the visible TOC entries",
                  entry.startswith('# ARIA outline') and '\nshell:\n' in entry
                  and [t for t in ('Topic One', 'Topic Two') if f'link "{t}"' in entry]
                  == visible_at_entry, entry[:600])
            check(f"CLI {label}: toc outline shows the expanded folder",
                  'link "Topic One"' in toc and 'link "Topic Two"' in toc, toc[:600])
            check(f"CLI {label}: topic outline has the topic frame's heading",
                  'heading "Topic Two" [level=1]' in page
                  and 'heading "Topic Two"' not in shell
                  and shell.endswith('# #page_iframe: topic-2.html'), topic[-600:])
        for viewport in summary['viewports']:
            steps = {s['name']: s for s in viewport['steps']}
            types = sorted({e['type'] for e in steps['topic']['events']})
            check(f"CLI {viewport['viewport']}: topic step lists console, page and HTTP errors",
                  types == ['console-error', 'http', 'pageerror'], str(types))
            check(f"CLI {viewport['viewport']}: clean steps list nothing",
                  steps['entry']['events'] == [] and steps['search']['events'] == [])
            check(f"CLI {viewport['viewport']}: unknown landmark flagged not-found",
                  [e['type'] for e in steps['landmark']['events']] == ['not-found'])
            check(f"CLI {viewport['viewport']}: topic step opened Topic Two",
                  steps['topic']['detail'] == 'Topic Two')
        check('CLI: summary.md written', '| 3 | topic (Topic Two) | ok | 4 |'
              in (out / 'summary.md').read_text(encoding='utf-8'))

        out = Path(tmp) / 'custom'
        steps = Path(tmp) / 'steps.json'
        steps.write_text(json.dumps([
            {'toc': 'Topic Two', 'name': 'hidden entry'},
            {'wait': 'h1', 'frame': 'page'},
            {'viewport': '800x600'},
            {'scroll': 200},
            {'screenshot': 'whole', 'full_page': True},
        ]), encoding='utf-8')
        proc = run_cli(str(FIXTURE), '--out', str(out), '--viewport', 'desktop', '--steps', str(steps))
        summary = json.loads((out / 'summary.json').read_text(encoding='utf-8'))
        steps_run = summary['viewports'][0]['steps']
        shots = sorted(p.name for p in (out / 'desktop').glob('*.png'))
        check('CLI: step file runs toc by title (collapsed folder), wait in a frame, viewport, scroll',
              proc.returncode == 0 and [s['name'] for s in steps_run]
              == ['entry', 'hidden-entry', 'wait', 'viewport', 'scroll', 'whole']
              and steps_run[1]['detail'] == 'Topic Two' and shots[-1] == '06-whole.png',
              proc.stderr[-800:])

        out = Path(tmp) / 'fail'
        proc = run_cli(str(FIXTURE), '--out', str(out), '--viewport', 'desktop', '--timeout', '2000',
                       '--step', 'click=#no-such-element', '--step', 'menu')
        summary = json.loads((out / 'summary.json').read_text(encoding='utf-8'))
        steps = summary['viewports'][0]['steps']
        check('CLI: a failed step exits 1 and stops the walk',
              proc.returncode == 1 and len(steps) == 2 and not steps[1]['ok']
              and (out / 'desktop' / '02-click.png').is_file()
              and steps[1]['outline'] == 'desktop/02-click.aria.yml', proc.stderr[-800:])

        proc = run_cli(str(FIXTURE), '--load-test', '--screenshot', str(Path(tmp) / 'load.png'))
        result = json.loads(proc.stdout) if proc.stdout.strip() else {}
        check('CLI --load-test: good site exits 0 with success',
              proc.returncode == 0 and result.get('success') is True
              and result['components']['toc']['present'] and (Path(tmp) / 'load.png').is_file(),
              proc.stderr[-800:])

    # Ctrl+C mid-walk, simulated in a child so a hang fails by timeout.
    with tempfile.TemporaryDirectory() as tmp:
        code = (
            'import _thread, contextlib, importlib.util, json, socket, sys, threading, time\n'
            'spec = importlib.util.spec_from_file_location("la", sys.argv[1])\n'
            'la = importlib.util.module_from_spec(spec); spec.loader.exec_module(la)\n'
            'ports = []; real = la.site\n'
            '@contextlib.contextmanager\n'
            'def spy(target):\n'
            '    with real(target) as url:\n'
            '        ports.append(int(url.split(":")[2].split("/")[0])); yield url\n'
            'la.site = spy\n'
            'def fire():\n'
            '    while not ports: time.sleep(0.05)\n'
            '    time.sleep(1); _thread.interrupt_main()\n'
            'threading.Thread(target=fire, daemon=True).start()\n'
            'rc = la.main([sys.argv[2], "--out", sys.argv[3], "--search", "alpha"])\n'
            's = socket.socket(); s.settimeout(0.5); closed = s.connect_ex(("127.0.0.1", ports[0])) != 0\n'
            'print(json.dumps({"rc": rc, "closed": closed, "threads": sum(1 for t in threading.enumerate()'
            ' if t.name == "look-around-http")}))\n'
        )
        try:
            proc = subprocess.run([sys.executable, '-c', code, str(SCRIPT_PATH), str(FIXTURE), tmp],
                                  capture_output=True, encoding='utf-8', errors='replace', timeout=120)
            last = proc.stdout.strip().splitlines()[-1] if proc.stdout.strip() else '{}'
            state = json.loads(last)
        except (subprocess.TimeoutExpired, json.JSONDecodeError) as exc:
            state = {'error': str(exc)}
        check('CLI: Ctrl+C mid-walk exits 130 with the server stopped',
              state.get('rc') == 130 and state.get('closed') is True and state.get('threads') == 0,
              str(state))

    proc = run_cli(str(FIXTURE), '--load-test', '--entry', 'stuck.html', '--timeout', '3000')
    result = json.loads(proc.stdout) if proc.stdout.strip() else {}
    check('CLI --load-test: stuck spinner exits 1 even with Parcels.loaded_all',
          proc.returncode == 1 and result.get('preloadCleared') is False
          and result.get('parcelsLoadedAll') is True, proc.stderr[-800:])


def ensure_utf8() -> None:
    """Make this verifier Unicode-safe on locale-codepage consoles (Windows
    cp1252) and start its Python children in UTF-8 mode. See CONTRIBUTING.md
    "New Python Tools"."""
    os.environ.setdefault('PYTHONUTF8', '1')
    for stream in (sys.stdout, sys.stderr):
        try:
            stream.reconfigure(encoding='utf-8')
        except (AttributeError, ValueError):
            pass


def main() -> int:
    ensure_utf8()
    test_viewports()
    test_json_steps()
    test_cli_steps()
    test_step_file()
    test_walk_building()
    test_targets()
    test_format_settings()
    test_server()
    test_cli()
    failed = [name for name, ok in _results if not ok]
    print()
    print(f"{len(_results) - len(failed)}/{len(_results)} passed")
    return 1 if failed else 0


if __name__ == '__main__':
    sys.exit(main())
