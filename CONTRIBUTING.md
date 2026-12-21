# Contributing to WebWorks Agent Skills

## How to Contribute

- Enhance existing skills
- Add new skills for other formats or workflows
- Improve helper scripts
- Report bugs and suggest features

## Repository Structure

```
plugins/
├── webworks-agent-skills/         # Native plugin (owned by this repo)
│   ├── .claude-plugin/plugin.json
│   └── skills/
│       └── skill-name/
│           ├── SKILL.md           # Skill definition
│           ├── scripts/           # Helper scripts (optional)
│           │   └── lib/           # Shared Python modules
│           └── references/        # Reference documentation
├── windows-ui-automation/         # Generic Windows UI Automation plugin (owned by this repo)
│   ├── .claude-plugin/plugin.json
│   └── skills/windows-ui-automation/
└── humanizer/                     # Vendored from blader/humanizer
    ├── .claude-plugin/plugin.json # Plugin wrapper (owned by this repo)
    ├── README.md                  # Vendoring decision and divergence plan
    └── skills/
        └── humanizer/             # Vendored copy (see UPSTREAM.md)
            ├── SKILL.md
            ├── LICENSE            # Upstream MIT license, preserved unchanged
            └── UPSTREAM.md        # Source URL, last sync SHA, port process
```

## Version Markers

One `main` serves every supported ePublisher version (2024.1 and later), and
customers on all of them install it. Content that is not true for all of them
says so with a marker. Markers are permanent: a customer on an older version
needs them after a newer version ships, so nothing is stripped at a release.

- **Added**: `(<version>+)`, or `(<version>.<build>+)` for something that
  arrived in a later build of a version. Examples: `(2026.1+)`,
  `(2026.1.4788+)`.
- **Ended**: `(through <version>)` or `(through <version>.<build>)`, naming
  the last version or build the content is true for. Example:
  `(through 2025.1)`.
- **A wholly new reference file** opens with a banner in place of a marker on
  every line: `> **Applies to ePublisher <version> and later.**`
- **No marker** means true for every supported version.
- **A build that has no number yet** is written `<version>.next`, as in
  `(2026.1.next+)`. When the build is named, replace `next` with its number,
  in the markers and in the index.

Write no other form ("new in 2026.1", "before 2026.1", "2025.1 and earlier",
"earlier versions", "2026.1 build 4785"), and no release status beside a
marker ("pre-release").

**The index** is the epublisher skill's `references/version-compatibility.md`:
a section per version, and a line per build that added something.

- Every version or build that a marker names is listed there.
- It is the only place that says whether a version or build is released. When
  one is released, change its status there; the markers stay as they are.
- Each ePublisher skill's SKILL.md has the same short "Version in Use"
  section, which sends the agent to the index only when an answer relies on
  marked content. A new ePublisher skill copies it unchanged.

The repository is public, so content for a build that is not yet released can
be read before the release. The marker controls what an agent tells a
customer, so a change does not wait for the release.

Verify before you push:

```bash
python scripts/check-version-markers.py
```

The checker fails on a marker that names a version or build the index does
not list, and on a version gate written in another form.

## Skill Content Standard

Skills are read by agents, which act on every line. These rules keep them lean
and sourced. They live here, outside `plugins/webworks-agent-skills/`, so they
never load into a user's session.

- **Write for an agent.** State what is true and what to do. No tutorials,
  narrative, or checklists the agent can't act on.
- **Source every claim**: a trunk path or revision, a shipping format file, or
  a `.resx` string. Fix or cut what you can't confirm, and list each
  correction with its source in the commit message.
- **One home per fact.** Project, resolver, and format-trait facts live in the
  `epublisher` skill; other skills link to them.
- **Point to the script** when a script does the step, rather than writing
  the step out.
- **Keep SKILL.md short** ([Size Limit](#size-limit)), with detail in
  `references/` files that load on demand. The `description` names concrete
  triggers: file types, tasks, symptoms.
- **No customer names or support case numbers.** The repository is public.
- **Label WebWorks conventions as conventions**, not as product behavior, and
  give them no [version marker](#version-markers).

Also follow [Version Markers](#version-markers), [New Python Tools](#new-python-tools),
and [Versioning](#versioning).

## SKILL.md Authoring

### Size Limit

Keep SKILL.md files under **500 lines**. If a skill exceeds this limit:

1. Move detailed examples to `references/examples.md`
2. Move edge cases and validation rules to `references/syntax-reference.md`
3. Keep only essential syntax and quick reference in SKILL.md

### Special Characters

Avoid these character sequences in markdown tables - they cause bash parsing errors during skill loading:

- `` `!` `` (backtick-exclamation-backtick)
- `` `$` `` (backtick-dollar-backtick)

Use bullet lists instead of tables for syntax documentation with special characters.

See [docs/solutions/bash-syntax-errors-in-skill-tables.md](docs/solutions/bash-syntax-errors-in-skill-tables.md) for details.

## Development Guidelines

- **Python scripts:** Parsing, validation, complex logic
- **PowerShell scripts (Windows PowerShell 5.1 baseline):** Program wrappers with error handling for Windows-only tools (e.g., AutoMap)
- **Documentation:** Clear language with examples
- **Testing:** Validate with real ePublisher projects

### New Python Tools

Start new Python tools from [`templates/skill-python-tool.py`](templates/skill-python-tool.py). ePublisher content is Unicode-first (Japanese outputs, CJK landmark IDs, non-ASCII group names), and Python on Windows defaults console I/O, subprocess pipes, and text-mode file I/O to the locale codepage (cp1252/cp932) — so a tool written without explicit encodings breaks on real projects the first time it meets non-ASCII content (#118). The template bakes in the three rules:

1. Call `ensure_utf8()` first thing in `main()` — Python children spawned later start in full UTF-8 mode, and the tool's own stdout/stderr print Unicode safely on any console.
2. Always pass `encoding='utf-8'` to text-mode `open()` / `read_text()` / `write_text()`.
3. Never use bare `text=True` with `subprocess.run` — use the template's `run_utf8()` or pass `encoding='utf-8'` explicitly (pipe decoding ignores `PYTHONIOENCODING`).

Rules 2 and 3 are per-call-site because UTF-8 mode cannot be enabled retroactively for a running interpreter — `ensure_utf8()` covers children and stdio only.

The template also opens with a **Python 3.10+ guard**, placed right after the module docstring and before any other import. Keep it first: the tools use PEP 585/604 type hints, which raise a bare `TypeError` at import time on Python 3.9 and earlier, and an agent may find an older Python first, such as one bundled with another product (#163). Don't use syntax newer than 3.6 (such as `:=` or `match`) anywhere in a tool: Python compiles the whole file before running its first line, so new syntax anywhere fails before the guard can run. Newer runtime features (type hints, standard-library APIs) are safe below the guard.

Verify before you push:

```bash
python scripts/check-python-utf8.py
```

The checker statically enforces all three rules (plus the entry-point preamble) across `plugins/`, `templates/`, and `scripts/`, and exits 1 with `file:line` findings on any violation.

## Versioning

Bump the plugin version in every change to the plugin, **before it is pushed** to `main`, using the bump script:

```bash
scripts/bump-version.sh patch  # 2.1.0 → 2.1.1 (bug fixes)
scripts/bump-version.sh minor  # 2.1.0 → 2.2.0 (new features)
scripts/bump-version.sh major  # 2.1.0 → 3.0.0 (breaking changes)
```

The script updates both version locations automatically:
- `plugins/webworks-agent-skills/.claude-plugin/plugin.json`
- `.claude-plugin/marketplace.json`

**Note:** The `windows-ui-automation` plugin has its own version in `plugins/windows-ui-automation/.claude-plugin/plugin.json`, which `bump-version.sh` does not manage. Bump it by hand, by the same rules, in every change to that plugin.

**Note:** The `humanizer` plugin version in `plugins/humanizer/.claude-plugin/plugin.json` is owned by this repo (the skill is now vendored, not a submodule). It is **not** managed by `bump-version.sh` — bump it manually when humanizer behavior diverges from the vendored baseline. See [plugins/humanizer/skills/humanizer/UPSTREAM.md](plugins/humanizer/skills/humanizer/UPSTREAM.md).

**When to bump:**

| Type | Use For | Example |
|------|---------|---------|
| `patch` | Bug fixes, docs, minor improvements | 2.1.0 → 2.1.1 |
| `minor` | New skills, new features, enhancements | 2.1.0 → 2.2.0 |
| `major` | Breaking changes, major restructuring | 2.1.0 → 3.0.0 |

**Note:** Claude Code is aware of this workflow via CLAUDE.md and runs the bump script before a push.

## Vendored Plugins

The `humanizer` plugin is a vendored copy of [blader/humanizer](https://github.com/blader/humanizer). It used to be a git submodule but is now maintained as plain files in this repo. No `git submodule init` step is required — a plain `git clone` is sufficient.

**Modifying the vendored skill:** Edit the files under `plugins/humanizer/skills/humanizer/` directly. Behavior changes diverge from upstream by design (skill-file auto-detection, dual-audience profiles). Bump `plugins/humanizer/.claude-plugin/plugin.json` manually when behavior diverges.

**Porting upstream changes:** Review the process in [plugins/humanizer/skills/humanizer/UPSTREAM.md](plugins/humanizer/skills/humanizer/UPSTREAM.md). Manual port only — no automated sync.

## Submitting Changes

WebWorks pushes its changes straight to `main`, with no pull request. A change that
follows an ePublisher Trac ticket is pushed by the session that commits the ticket,
after the committer has read its diff. A push that changes `plugins/` reaches plugin users
on their next update, so run the checks above and bump the version first. `main` takes no
force push.

1. Test thoroughly
2. Run the checks above
3. Run `scripts/bump-version.sh <type>` when the change touches `plugins/`
4. Commit and push to `main`

## License

Contributions are licensed under the project's MIT License.
