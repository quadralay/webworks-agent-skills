#!/usr/bin/env python3
"""
parse-url-maps.py

Parses url_maps.xml from Reverb output to extract Context Sensitive Help (CSH)
link mappings. Returns JSON with all CSH entries.

Usage:
    python parse-url-maps.py <url-maps-file> [format] [--check]

Arguments:
    url-maps-file - Path to url_maps.xml from Reverb output
    format        - Output format: json (default) or table
    --check       - Also report topics whose file is missing on disk and
                    topic names repeated within one context

Output:
    JSON array of CSH mappings with topic_id, context, url, exact_url,
    static_url, and title. With --check, a JSON object
    {"topics": [...], "missing_files": [...], "duplicates": [...]}.

Exit codes:
    0 - parsed (and, with --check, no missing files or duplicates)
    1 - --check found missing files or duplicates
    2 - file missing or not parseable XML

url_maps.xml structure (written by Shared/reverb/url_maps.xsl):
    <Report version="1.0" xmlns="urn:WebWorks-Reports-Schema">
      <Project projectID=".." formatVersion=".." runtimeVersion="..">
        <Entry name="default" href="index.html"/>
        <TopicMap>
          <Topic context="<group context>" topic="whats_new"
                 path="Getting Started\\whats_new.html" title="What's New"
                 href="index.html#context/whats_new"
                 hrefExact="index.html#context/<group context>/whats_new"
                 groupID=".." documentID=".."/>
        </TopicMap>
        <PageMap>...</PageMap>
        <BaggageMap>...</BaggageMap>
      </Project>
    </Report>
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
import xml.etree.ElementTree as ET
from pathlib import Path
from typing import Optional

# ANSI color codes
RED = '\033[0;31m'
GREEN = '\033[0;32m'
YELLOW = '\033[1;33m'
NC = '\033[0m'

DEBUG = os.environ.get('DEBUG', '0') == '1'


def debug_log(message: str) -> None:
    """Print debug message to stderr."""
    if DEBUG:
        print(f"{YELLOW}[DEBUG]{NC} {message}", file=sys.stderr)


def error_log(message: str) -> None:
    """Print error message to stderr."""
    print(f"{RED}[ERROR]{NC} {message}", file=sys.stderr)


def success_log(message: str) -> None:
    """Print success message to stderr."""
    print(f"{GREEN}[SUCCESS]{NC} {message}", file=sys.stderr)


class UrlMapsError(Exception):
    """url_maps.xml is missing or unreadable."""


def parse_url_maps(url_maps_file: str) -> list[dict]:
    """Parse url_maps.xml and extract CSH topic mappings."""
    debug_log(f"Parsing url_maps.xml: {url_maps_file}")

    if not Path(url_maps_file).is_file():
        raise UrlMapsError(f"url_maps.xml not found: {url_maps_file}")

    try:
        tree = ET.parse(url_maps_file)
        root = tree.getroot()
    except ET.ParseError as e:
        raise UrlMapsError(f"Failed to parse XML: {e}") from e
    except OSError as e:
        raise UrlMapsError(f"Failed to read file: {e}") from e

    # Handle namespace - Reverb uses this namespace in url_maps.xml
    ns = {'ww': 'urn:WebWorks-Reports-Schema'}

    # Find TopicMap element (with and without namespace)
    topic_map = root.find('.//ww:TopicMap', ns)
    if topic_map is None:
        topic_map = root.find('.//TopicMap')
    if topic_map is None:
        debug_log("No TopicMap section found in url_maps.xml")
        return []

    # Extract Topic elements (with and without namespace)
    topics = []
    topic_elements = topic_map.findall('ww:Topic', ns)
    if not topic_elements:
        topic_elements = topic_map.findall('Topic')
    for topic_elem in topic_elements:
        topic_id = topic_elem.get('topic', '')
        url = topic_elem.get('href', '')
        path = topic_elem.get('path', '')
        title = topic_elem.get('title', '')

        # path is a Windows file path relative to url_maps.xml
        static_url = path.replace('\\', '/')

        if topic_id and url and static_url:
            topics.append({
                'topic_id': topic_id,
                'context': topic_elem.get('context', ''),
                'url': url,
                'exact_url': topic_elem.get('hrefExact', ''),
                'static_url': static_url,
                'title': title
            })

    count = len(topics)
    if count > 0:
        success_log(f"Found {count} CSH topics")
    else:
        debug_log("TopicMap is empty (no CSH links configured)")

    return topics


def check_topics(url_maps_file: str, topics: list[dict]) -> tuple[list[dict], list[dict]]:
    """Return (topics whose file is missing, topic names repeated in one context).

    The same topic name in different contexts (groups) is legal: the bare
    #context/<topic> href opens the first group that has it, and hrefExact
    picks one. Only a repeat within one context is ambiguous.
    """
    base = Path(url_maps_file).parent
    missing = [t for t in topics if not (base / t['static_url']).is_file()]
    seen: dict[tuple[str, str], int] = {}
    for t in topics:
        key = (t['context'], t['topic_id'])
        seen[key] = seen.get(key, 0) + 1
    duplicates = [{'context': c, 'topic_id': tid, 'count': n}
                  for (c, tid), n in sorted(seen.items()) if n > 1]
    return missing, duplicates


def format_as_table(topics: list[dict]) -> str:
    """Format topics as a human-readable table."""
    if not topics:
        return "No Context Sensitive Help links configured"

    lines = [
        "Context Sensitive Help Links:",
        "\u2501" * 95,
        f"{'Topic ID':<21} {'URL':<29} {'Static URL (no javascript)':<30} Title",
        "\u2500" * 95
    ]

    for topic in topics:
        lines.append(
            f"{topic['topic_id']:<21} {topic['url']:<29} {topic['static_url']:<30} {topic['title']}"
        )

    return '\n'.join(lines)


def ensure_utf8() -> None:
    """Make this tool Unicode-safe regardless of the caller's environment.

    UTF-8 mode is read at interpreter startup, so the setdefault only
    affects Python children spawned later; the reconfigure handles this
    process's own stdio on locale-codepage consoles (Windows cp1252).
    See CONTRIBUTING.md "New Python Tools".
    """
    os.environ.setdefault('PYTHONUTF8', '1')
    for stream in (sys.stdout, sys.stderr):
        try:
            stream.reconfigure(encoding='utf-8')
        except (AttributeError, ValueError):
            pass


def main() -> int:
    ensure_utf8()
    parser = argparse.ArgumentParser(
        description='Parse url_maps.xml from Reverb output to extract CSH link mappings.',
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog="""
Examples:
    # Output CSH links as JSON (default)
    %(prog)s output/url_maps.xml

    # Output CSH links as table
    %(prog)s output/url_maps.xml table

    # Also check that every topic's file exists and no context repeats a topic
    %(prog)s output/url_maps.xml --check
"""
    )

    parser.add_argument('url_maps_file', metavar='url-maps-file',
                        help='Path to url_maps.xml from Reverb output')
    parser.add_argument('format', nargs='?', default='json',
                        choices=['json', 'table'],
                        help='Output format: json (default) or table')
    parser.add_argument('--check', action='store_true',
                        help='Report missing topic files and per-context duplicates')

    args = parser.parse_args()

    try:
        topics = parse_url_maps(args.url_maps_file)
    except UrlMapsError as e:
        error_log(str(e))
        return 2

    if not args.check:
        if args.format == 'json':
            print(json.dumps(topics, indent=2))
        else:
            print(format_as_table(topics))
        return 0

    missing, duplicates = check_topics(args.url_maps_file, topics)
    if args.format == 'json':
        print(json.dumps({'topics': topics, 'missing_files': missing,
                          'duplicates': duplicates}, indent=2))
    else:
        print(format_as_table(topics))
        print(f"\n{len(topics)} topics, {len(missing)} missing files, "
              f"{len(duplicates)} duplicate topic names within a context")
        for t in missing:
            print(f"  missing: {t['static_url']} (topic {t['topic_id']})")
        for d in duplicates:
            print(f"  duplicate: {d['topic_id']} x{d['count']} in context {d['context']}")
    return 1 if missing or duplicates else 0


if __name__ == '__main__':
    sys.exit(main())
