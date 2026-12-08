#!/usr/bin/env python3
"""
check-version-markers.py

Static check of the ePublisher version markers in the skills' Markdown
(CONTRIBUTING.md "Version Markers"). Run from the repo root; exits 1 with
file:line findings.

Rules:
    unlisted-version   A marker names a version that has no
                       "### ePublisher <version>" section in the index.
    unlisted-build     A marker names a build that has no
                       "- `<version>.<build>`" line in the index.
    retired-form       A version gate written in a form other than the
                       markers below.

Markers:
    (2026.1+)  (2026.1.4788+)  (2026.1.next+)     added in that version/build
    (through 2025.1)  (through 2026.1.4787)       ended after it
    > **Applies to ePublisher 2026.1 and later.** banner of a new file

The index is the epublisher skill's references/version-compatibility.md.

Usage:
    python scripts/check-version-markers.py [root ...]

Roots default to plugins/webworks-agent-skills/skills. Folders named
"tests" are skipped.

Exit codes:
    0 - Clean.
    1 - Findings reported.
    2 - IO failure, or the index lists no versions.
"""

import sys

# Fail clearly on an old interpreter before any import or annotation that
# needs a newer one (PEP 585 hints raise TypeError on 3.8, PEP 604 on 3.9).
if sys.version_info < (3, 10):
    sys.exit('This tool requires Python 3.10 or later; found Python '
             + sys.version.split()[0]
             + '. On Windows, run it with the Python launcher: py -3 '
             + ' '.join(sys.argv))

import os
import re
from pathlib import Path

# ANSI color codes (shared house style across skill tools)
RED = '\033[0;31m'
GREEN = '\033[0;32m'
YELLOW = '\033[1;33m'
NC = '\033[0m'

SKILLS_ROOT = 'plugins/webworks-agent-skills/skills'
INDEX = Path(SKILLS_ROOT) / 'epublisher' / 'references' / 'version-compatibility.md'
DEFAULT_ROOTS = [SKILLS_ROOT]
SKIP_DIRS = {'tests', 'node_modules', '.git', '__pycache__'}

VERSION = r'\d{4}\.\d+'
BUILD = r'(?:\d{4}|next)'

INDEX_VERSION = re.compile(rf'^### ePublisher ({VERSION})\s*$')
INDEX_BUILD = re.compile(rf'^- `({VERSION})\.({BUILD})`')

BANNER = re.compile(rf'> \*\*Applies to ePublisher ({VERSION}) and later\.\*\*')
MARKERS = [
    re.compile(rf'(?<![\w.])({VERSION})(?:\.({BUILD}))?\+'),
    re.compile(rf'\bthrough ({VERSION})(?:\.({BUILD}))?(?!\w|\.\d)', re.I),
    re.compile(rf'(?<![\w.])({VERSION})\.(next)\b'),
    BANNER,
]

ADDED_HINT = 'write (<version>+) or (<version>.<build>+)'
ENDED_HINT = 'write (through <version>), naming the last version it is true for'
RETIRED = [
    (re.compile(rf'\bnew in (?:ePublisher )?{VERSION}', re.I), ADDED_HINT),
    (re.compile(rf'\bsince (?:ePublisher )?{VERSION}', re.I), ADDED_HINT),
    (re.compile(rf'{VERSION}(?:\.\d{{4}})? (?:and|or) (?:later|newer)', re.I), ADDED_HINT),
    (re.compile(rf'\b(?:before|prior to) (?:ePublisher )?{VERSION}', re.I), ENDED_HINT),
    (re.compile(rf'\bpre-{VERSION}', re.I), ENDED_HINT),
    (re.compile(rf'{VERSION}(?:\.\d{{4}})? (?:and|or) (?:earlier|older)', re.I), ENDED_HINT),
    (re.compile(r'\bearlier versions?\b', re.I), ENDED_HINT),
    (re.compile(r'\bbuilds? \d{4}\b', re.I), 'write the build as <version>.<build>'),
    (re.compile(r'(?<![\w.])\d{4}\+'), 'write the build as <version>.<build>+'),
    (re.compile(r'pre-release\)', re.I),
     'release status belongs in the index, not beside a marker'),
]


def ensure_utf8() -> None:
    """Make this tool Unicode-safe regardless of the caller's environment.

    UTF-8 mode is read at interpreter startup, so the setdefault only
    affects Python children spawned later; the reconfigure handles this
    process's own stdio on locale-codepage consoles (Windows cp1252).
    """
    os.environ.setdefault('PYTHONUTF8', '1')
    for stream in (sys.stdout, sys.stderr):
        try:
            stream.reconfigure(encoding='utf-8')
        except (AttributeError, ValueError):
            pass


def read_index(path: Path) -> tuple[set, set]:
    """Return the versions and (version, build) pairs the index lists."""
    versions: set = set()
    builds: set = set()
    for line in path.read_text(encoding='utf-8').splitlines():
        heading = INDEX_VERSION.match(line)
        if heading:
            versions.add(heading.group(1))
        build = INDEX_BUILD.match(line)
        if build:
            builds.add((build.group(1), build.group(2)))
    return versions, builds


def check_file(path: Path, versions: set, builds: set) -> list:
    """Return (line, rule, message) findings for one Markdown file."""
    findings: list = []
    lines = path.read_text(encoding='utf-8').splitlines()
    for number, line in enumerate(lines, start=1):
        seen: set = set()
        for pattern in MARKERS:
            for match in pattern.finditer(line):
                version = match.group(1)
                build = match.group(2) if match.re.groups > 1 else None
                if (version, build) in seen:
                    continue
                seen.add((version, build))
                if version not in versions:
                    findings.append((
                        number, 'unlisted-version',
                        f"'{match.group(0)}' names {version}, which has no "
                        f"'### ePublisher {version}' section in the index",
                    ))
                elif build and (version, build) not in builds:
                    findings.append((
                        number, 'unlisted-build',
                        f"'{match.group(0)}' names {version}.{build}, which has "
                        f"no '- `{version}.{build}`' line in the index",
                    ))

        for pattern, hint in RETIRED:
            match = pattern.search(BANNER.sub('', line))
            if match:
                findings.append((
                    number, 'retired-form', f"'{match.group(0)}': {hint}",
                ))
    return findings


def iter_markdown_files(roots: list) -> list:
    result = []
    for root in roots:
        root_path = Path(root)
        if not root_path.exists():
            continue
        for path in sorted(root_path.rglob('*.md')):
            if any(part in SKIP_DIRS for part in path.parts):
                continue
            result.append(path)
    return result


def main() -> int:
    ensure_utf8()

    try:
        versions, builds = read_index(INDEX)
    except (OSError, UnicodeDecodeError) as e:
        print(f"{RED}[ERROR]{NC} {INDEX}: {e}", file=sys.stderr)
        return 2
    if not versions:
        print(f"{RED}[ERROR]{NC} {INDEX} has no '### ePublisher <version>' "
              "section", file=sys.stderr)
        return 2

    roots = sys.argv[1:] or DEFAULT_ROOTS
    files = iter_markdown_files(roots)
    if not files:
        print(f"{RED}[ERROR]{NC} no Markdown files found under: "
              f"{', '.join(roots)}", file=sys.stderr)
        return 2

    total = 0
    for path in files:
        try:
            findings = check_file(path, versions, builds)
        except (OSError, UnicodeDecodeError) as e:
            print(f"{RED}[ERROR]{NC} {path}: {e}", file=sys.stderr)
            return 2
        for line, rule, message in findings:
            total += 1
            print(f"{YELLOW}{path}:{line}{NC} [{rule}] {message}")

    if total:
        print(f"\n{RED}FAIL:{NC} {total} finding(s) across {len(files)} file(s)")
        return 1
    print(f"{GREEN}OK:{NC} {len(files)} file(s); every version marker is "
          f"listed in {INDEX.as_posix()}")
    return 0


if __name__ == '__main__':
    sys.exit(main())
