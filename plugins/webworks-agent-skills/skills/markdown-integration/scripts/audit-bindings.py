#!/usr/bin/env python3
"""
audit-bindings.py

Report, per target, the Markdown++ variables and conditions the ePublisher
Markdown adapter will leave unresolved, and links into files that are reached
only through an include.

Reads a project (.wep, .wrp, .wxsp) or an AutoMap job (.waj). For a job, the
documents come from its <Files> (or, for a .wep/.wrp built in place, from the
project) and each target's values are the project's or Stationery's
<FormatConfiguration> overlaid with the job's <Conditions> and <Variables>.
Includes are expanded the way the adapter does it: paths relative to the
including file, .md files only, recursive includes skipped.

Findings (one line each, grouped by target):
    literal-variable    $name; has no value for the target, or Use Document
                        Value is on: it is published as the literal $name;
    hyphen-variable     $name-with-hyphen; is not substituted before
                        ePublisher 2027.1 (pre-release)
    indented-variable   $name; on list content indented four or more spaces
                        (such as a list item's continuation paragraph) is
                        not substituted before ePublisher 2027.1 (pre-release)
    unset-condition     condition has no value for the target, or Use Document
                        Value is on: both <!--condition:x--> and
                        <!--condition:!x--> content is published
    include-only-link   a link names a file that is not a project document
                        and comes in only by include: it publishes as plain
                        text, or as a raw .md copy in baggage/

Usage:
    python audit-bindings.py <project.wep|.wrp|.wxsp|job.waj> [--target NAME] [--json]

Exit codes:
    0 - No findings.
    1 - Findings reported, or usage error (unknown target).
    2 - Parse failure or IO failure (file missing, malformed XML).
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
import json
import os
import re
import xml.etree.ElementTree as ET
from pathlib import Path

RED = '\033[0;31m'
GREEN = '\033[0;32m'
YELLOW = '\033[1;33m'
NC = '\033[0m'

PROJECT_NS = 'urn:WebWorks-Publish-Project'

# The adapter's own patterns (Adapters/helper/markdown/markdown/patterns.py,
# variables.py). Includes, conditions, and links skip code fences and code
# spans, which may run across lines; variables skip code fences, one-line code
# spans, and indented code blocks (see code_blocks).
CODE_FENCE = re.compile(r'^[ ]*```[\w\W]*?^[ ]*```', re.MULTILINE)
CODE_SPAN = re.compile(r'`(?:[^`\n]|(?!(?:\n|\s){2,})\n)+?`')
VARIABLE_CODE_SPAN = re.compile(r'`[^`\n\f\r]*`')
LIST_BULLET = re.compile(r' *(?:[*+-]|\d+\.) +')
# Before 2027.1, variables also skip every line indented four or more spaces.
INDENTED_LINE = re.compile(r'^ {4,}.*$', re.MULTILINE)
INCLUDE = re.compile(r'^[ ]{0,3}<!--[ ]*include[ ]*:[ ]*(.+?)[ ]*-->[ ]*$', re.MULTILINE)
CONDITION = re.compile(r'<!--[ ]*condition[ ]*:[ ]*([\w ,!-]+)[ ]*-->')
# The adapter substitutes \w[\w-]* names from 2027.1 and [\w]+ names before.
VARIABLE = re.compile(r'(?<!\\)\$(\w[\w-]*);')
LINK = re.compile(r'\]\(\s*<?([^)\s>]+)')
LINK_DEFINITION = re.compile(r'^[ ]{0,3}\[[^\]]+\]:[ ]*<?(\S+?)>?(?:\s|$)', re.MULTILINE)
URI_SCHEME = re.compile(r'^[A-Za-z][A-Za-z0-9+.-]*:')


def ensure_utf8() -> None:
    """Unicode-safe stdio on any console; UTF-8 mode for Python children."""
    os.environ.setdefault('PYTHONUTF8', '1')
    for stream in (sys.stdout, sys.stderr):
        try:
            stream.reconfigure(encoding='utf-8')
        except (AttributeError, ValueError):
            pass


def error_log(message: str) -> None:
    print(f"{RED}[ERROR]{NC} {message}", file=sys.stderr)


def warn_log(message: str) -> None:
    print(f"{YELLOW}[WARN]{NC} {message}", file=sys.stderr)


def local_path(base: Path, relative: str) -> Path:
    """Resolve a project or job path (Windows separators) against base."""
    return Path(os.path.normpath(base / relative.replace('\\', '/')))


def key(path: Path) -> str:
    """Path comparison key; ePublisher runs on Windows, so ignore case."""
    return str(path).lower()


def strip_code(text: str) -> str:
    return CODE_SPAN.sub('', CODE_FENCE.sub('', text))


def item_indent(items: list, indent: int) -> int:
    """Close the list items a line falls outside of; return its indent in the innermost one."""
    for level, (bullet_indent, content_column) in enumerate(items):
        if indent <= bullet_indent:
            del items[level:]
            break
        indent = max(0, indent - content_column)
    return indent


def code_blocks(text: str) -> list[tuple[int, int]]:
    """(start, end) of code fences and indented code blocks, as the 2027.1 adapter finds them.

    An indented line is code when it sits four or more columns past the content
    column of its list item, or past the margin outside a list.
    """
    fences = [(m.start(), m.end()) for m in CODE_FENCE.finditer(text)]
    spans = []
    items = []
    pos = 0
    while pos < len(text):
        if fences and pos >= fences[0][0]:
            fence_start, fence_end = fences.pop(0)
            spans.append((fence_start, fence_end))
            for line in text[fence_start:fence_end].expandtabs(4).split('\n'):
                if line.strip(' '):
                    item_indent(items, len(line) - len(line.lstrip(' ')))
            pos = fence_end
            continue
        line_end = text.find('\n', pos)
        if line_end == -1:
            line_end = len(text)
        line = text[pos:line_end].expandtabs(4)
        content = line.lstrip(' ')
        if content:
            indent = item_indent(items, len(line) - len(content))
            if indent >= 4:
                spans.append((pos, line_end))
            else:
                bullet = LIST_BULLET.match(' ' * indent + content)
                if bullet:
                    items.append((indent, bullet.end()))
        pos = line_end + 1
    return spans


def variable_text(text: str) -> tuple[str, str]:
    """Split text into what the adapter substitutes and the indented lines only 2027.1 substitutes."""
    prose = []
    pos = 0
    for start, end in code_blocks(text):
        prose.append(text[pos:start])
        pos = end
    prose.append(text[pos:])
    text = VARIABLE_CODE_SPAN.sub('', '\n'.join(prose))
    return text, '\n'.join(INDENTED_LINE.findall(text))


def tag(element: ET.Element) -> str:
    return element.tag.rsplit('}', 1)[-1]


def children(element: ET.Element, name: str) -> list:
    return [child for child in element if tag(child) == name]


def bool_attr(element: ET.Element, name: str, default: bool) -> bool:
    value = element.get(name)
    if value is None or value == '':
        return default
    return value.strip().lower() == 'true'


def read_project(path: Path) -> tuple[dict, list]:
    """Return ({target name: {'conditions': {...}, 'variables': {...}}}, documents)."""
    root = ET.parse(path).getroot()
    names = {}
    for fmt in root.iter(f'{{{PROJECT_NS}}}Format'):
        if fmt.get('TargetID'):
            names[fmt.get('TargetID')] = fmt.get('TargetName', fmt.get('TargetID'))

    targets = {name: {'conditions': {}, 'variables': {}} for name in names.values()}
    for config in root.iter(f'{{{PROJECT_NS}}}FormatConfiguration'):
        name = names.get(config.get('TargetID', ''))
        if name is None:
            continue
        for conditions in children(config, 'Conditions'):
            for condition in children(conditions, 'Condition'):
                targets[name]['conditions'][condition.get('Name', '')] = {
                    'visible': (condition.get('Value', 'Visible').lower() == 'visible'),
                    'use_document_value': bool_attr(condition, 'UseDocumentValue', True),
                }
        for variables in children(config, 'Variables'):
            for variable in children(variables, 'Variable'):
                targets[name]['variables'][variable.get('Name', '')] = {
                    'value': variable.get('Value', ''),
                    'use_document_value': bool_attr(variable, 'UseDocumentValue', True),
                }

    documents = [local_path(path.parent, doc.get('Path', ''))
                 for doc in root.iter(f'{{{PROJECT_NS}}}Document') if doc.get('Path')]
    return targets, documents


def read_job(path: Path) -> tuple[dict, list]:
    """Overlay a job's target values on its Stationery's; documents from <Files>."""
    root = ET.parse(path).getroot()
    project = next(iter(children(root, 'Project')), None)
    if project is None or not project.get('path'):
        raise ValueError(f'{path}: no <Project path="..."> element')
    stationery_targets, stationery_documents = read_project(local_path(path.parent, project.get('path')))

    # A job on a .wep/.wrp builds the project's own documents and ignores
    # <Files>, unless the project is used as a stationery.
    project_path = project.get('path').lower()
    in_place = (project_path.endswith(('.wep', '.wrp'))
                and not bool_attr(project, 'useAsStationery', False))
    documents = [] if in_place else [local_path(path.parent, doc.get('path', ''))
                                     for doc in root.iter('Document') if doc.get('path')]
    if not documents:
        documents = stationery_documents

    targets = {}
    for targets_element in children(root, 'Targets'):
        for target in children(targets_element, 'Target'):
            name = target.get('name', '')
            base = stationery_targets.get(name, {'conditions': {}, 'variables': {}})
            merged = {'conditions': dict(base['conditions']), 'variables': dict(base['variables'])}
            for conditions in children(target, 'Conditions'):
                for condition in children(conditions, 'Condition'):
                    merged['conditions'][condition.get('name', '')] = {
                        'visible': bool_attr(condition, 'value', True),
                        'use_document_value': bool_attr(condition, 'UseDocumentValue', False),
                    }
            for variables in children(target, 'Variables'):
                for variable in children(variables, 'Variable'):
                    merged['variables'][variable.get('name', '')] = {
                        'value': variable.get('value', ''),
                        'use_document_value': bool_attr(variable, 'UseDocumentValue', False),
                    }
            targets[name] = merged
    return targets, documents


class Scan:
    """Names and links found in the documents and everything they include."""

    def __init__(self) -> None:
        self.variables: dict[str, set] = {}
        self.indented_variables: dict[str, set] = {}
        self.conditions: dict[str, set] = {}
        self.links: list[tuple[Path, str, Path]] = []
        self.files: dict[str, Path] = {}

    def add(self, table: dict, name: str, source: Path) -> None:
        table.setdefault(name, set()).add(str(source))

    def document(self, path: Path, chain: tuple = ()) -> None:
        if key(path) in chain:
            warn_log(f'recursive include skipped: {path}')
            return
        try:
            text = path.read_text(encoding='utf-8-sig')
        except (OSError, UnicodeDecodeError) as e:
            warn_log(f'{path}: {e}')
            return
        self.files[key(path)] = path

        substituted, indented = variable_text(text)
        for match in VARIABLE.finditer(substituted):
            self.add(self.variables, match.group(1), path)
        for match in VARIABLE.finditer(indented):
            self.add(self.indented_variables, match.group(1), path)

        text = strip_code(text)
        for match in CONDITION.finditer(text):
            for name in re.split(r'[ ,!]+', match.group(1)):
                if name:
                    self.add(self.conditions, name, path)
        for pattern in (LINK, LINK_DEFINITION):
            for match in pattern.finditer(text):
                target = match.group(1).split('#', 1)[0]
                if target and not URI_SCHEME.match(target):
                    self.links.append((path, match.group(1), local_path(path.parent, target)))
        for match in INCLUDE.finditer(text):
            included = local_path(path.parent, match.group(1))
            if included.suffix.lower() != '.md':
                warn_log(f'{path}: include is not a .md file: {match.group(1)}')
            elif not included.is_file():
                warn_log(f'{path}: include not found: {match.group(1)}')
            else:
                self.document(included, chain + (key(path),))


def audit(targets: dict, scan: Scan, document_keys: set) -> dict:
    results = {}
    for name, values in targets.items():
        findings = []
        for variable in sorted(scan.variables):
            where = sorted(scan.variables[variable])
            if '-' in variable:
                findings.append({'kind': 'hyphen-variable', 'name': variable, 'files': where})
            setting = values['variables'].get(variable)
            if setting is None or setting['use_document_value']:
                findings.append({'kind': 'literal-variable', 'name': variable, 'files': where})
        for condition in sorted(scan.conditions):
            setting = values['conditions'].get(condition)
            if setting is None or setting['use_document_value']:
                findings.append({'kind': 'unset-condition', 'name': condition,
                                 'files': sorted(scan.conditions[condition])})
        for variable in sorted(scan.indented_variables):
            findings.append({'kind': 'indented-variable', 'name': variable,
                             'files': sorted(scan.indented_variables[variable])})
        results[name] = findings

    link_findings = []
    for source, link, resolved in scan.links:
        if key(resolved) in scan.files and key(resolved) not in document_keys:
            link_findings.append({'kind': 'include-only-link', 'name': link, 'files': [str(source)]})
    return {'targets': results, 'links': link_findings}


def print_text(report: dict) -> None:
    for name, findings in report['targets'].items():
        status = f'{GREEN}OK{NC}' if not findings else f'{YELLOW}{len(findings)} finding(s){NC}'
        print(f'Target "{name}": {status}')
        for finding in findings:
            print(f"  {finding['kind']}: {finding['name']}  ({', '.join(finding['files'])})")
    for finding in report['links']:
        print(f"{finding['kind']}: {finding['name']}  ({finding['files'][0]})")


def main() -> int:
    ensure_utf8()

    parser = argparse.ArgumentParser(
        description='Report Markdown++ variables, conditions, and links ePublisher will leave unresolved.')
    parser.add_argument('input', help='Project (.wep, .wrp, .wxsp) or AutoMap job (.waj)')
    parser.add_argument('--target', help='Audit only this target (TargetName or job <Target name>)')
    parser.add_argument('--json', action='store_true', help='Print the report as JSON')
    args = parser.parse_args()

    source = Path(args.input)
    if not source.is_file():
        error_log(f'not a file: {source}')
        return 2

    try:
        if source.suffix.lower() == '.waj':
            targets, documents = read_job(source)
        else:
            targets, documents = read_project(source)
    except (OSError, ET.ParseError, ValueError) as e:
        error_log(str(e))
        return 2

    if args.target:
        if args.target not in targets:
            error_log(f'no target named "{args.target}"; targets: {", ".join(targets) or "none"}')
            return 1
        targets = {args.target: targets[args.target]}

    scan = Scan()
    markdown_documents = [doc for doc in documents if doc.suffix.lower() == '.md']
    for document in markdown_documents:
        scan.document(document)
    if not markdown_documents:
        warn_log('no Markdown++ (.md) documents found')

    report = audit(targets, scan, {key(doc) for doc in documents})
    if args.json:
        print(json.dumps(report, indent=2, ensure_ascii=False))
    else:
        print_text(report)

    has_findings = report['links'] or any(report['targets'].values())
    return 1 if has_findings else 0


if __name__ == '__main__':
    sys.exit(main())
