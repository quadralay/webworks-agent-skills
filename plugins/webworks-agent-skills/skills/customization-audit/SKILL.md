---
name: customization-audit
description: >
  AUTHORITATIVE REFERENCE for auditing WebWorks ePublisher advanced
  customizations (override files in a project's Formats/ or Targets/ folders)
  against the installed format files, usually when upgrading ePublisher or
  re-pointing a project's FormatVersion. Use when classifying overrides as
  forked copies or net-new files, finding upstream drift, recovering the
  fork-point version of un-annotated overrides, recommending removals (retired
  formats, orphans, backup cruft, redundant copies), or 3-way merging
  overrides onto a newer format version.
---

# customization-audit

`scripts/audit-overrides.py` does the audit. Where overrides live and which copy wins is in the epublisher skill (`references/file-resolver-guide.md`); this skill covers comparing them against the installation's files.

`enumerate`, `discover`, `audit`, `cleanup`, and `drift` only read. `reconcile` writes only with `--apply`, and backs up first (`references/reconcile-guide.md`). Before any `--apply`, ask the user to commit the project or copy its folder.

## Version in Use

Do this before answering. This skill serves every ePublisher version from 2024.1 on, and marks what only some of them have.

1. Find the installed build and the project's Base Format Version (epublisher skill, `references/version-compatibility.md` § Find the Version in Use).
2. Ignore content marked newer than that version: `(2026.1+)` needs that version, `(2026.1.4788+)` needs that build, and `(through 2025.1)` stopped being true after it. Content with no marker is true for every version. When the user asks for something their version lacks, say which version or build it needs.

## Commands

```bash
py -3 scripts/audit-overrides.py <command> --project <file.wep> [--install-root <dir>] [--format text|json]
```

`--install-root` is the folder holding the version folders, default `C:\Program Files\WebWorks\ePublisher` (each version is `<install-root>\<version>\`). Exit codes: 0 ok; 1 project file not found, `--from-version`/`--to-version` not installed (`drift`, `reconcile`), or no installed versions (`discover`); 2 invalid arguments.

| Command | Does | Options |
|---------|------|---------|
| `enumerate` | Lock state, target → format map, each override classified `forked-copy` or `net-new` | `--baseline-version` |
| `cleanup` | Removals: `retired-format`, `orphan-target`, `orphan-format`, `duplicate-backup`, `redundant-override` | `--baseline-version` |
| `discover` | Per-format fork-point across all installed versions, confidence, and staleness against the lock | |
| `audit` | 2-way diff per override, annotation and SCSS-prefix signals, SCSS missing variables, partial wiring, dangling `wwpage:attribute-*` references | `--baseline-version`, `--annotation-pattern <regex>` (repeatable; default `\bEPUB\d+\b`, `\bWEBWORKS\b`), `--theme-prefix <name>` (repeatable; default auto-detect) |
| `drift` | 3-way verdict per forked override: `manual-merge`, `auto-mergeable`, `fast-forward`, `redundant`, `in-sync`; lists files dropped upstream | `--to-version` (required), `--from-version` (default: the baseline below) |
| `reconcile` | Applies `cleanup` and `drift`, re-points a locked `FormatVersion` | `--to-version` (required), `--from-version`, `--apply`, `--backup-dir`, `--skip-removals`, `--skip-merge`, `--skip-lock-bump`, `--include-retired` |

Upgrade order: `enumerate` → `cleanup` → `discover` → `audit` → `drift` → `reconcile` (dry run) → `reconcile --apply`. Then rebuild with the automap skill.

`audit` flags to act on: `POSITIVE DRIFT suspect` (25+ baseline lines missing from the override), `UNANNOTATED` (override-only lines without a marker), `BUILD-BREAK RISK` (baseline SCSS variable missing from the override), `INCOMPLETE TEMPLATE` / dead partial (net-new SCSS partial no override imports), `NEGATIVE DRIFT` (unannotated `wwpage:attribute-*` value the baseline doesn't define).

## Baseline

The baseline is the installed format version an override is compared against:

- `FormatVersion="{Current}"` → `tracking`; baseline is `RuntimeVersion` (the version that last saved the project). The build itself uses the running installation, so pass `--baseline-version` if the project hasn't been saved since an upgrade.
- Any other `FormatVersion` → `locked`; baseline is that version. If it isn't installed, ePublisher builds with the current installation and the script reports the baseline as not on disk (Mode B).

Mode A (fork-point version installed, 3-way) versus Mode B (gone, 2-way plus inference), fork-point recovery, and where older format versions come from: `references/known-vs-unknown-baseline.md`.

## Rules

- `reconcile` keeps a `retired-format` folder (WebWorks Help 5.0, WebWorks Reverb) while any target still builds with that format, and lists it under `KEEP`. Both formats still ship, so deleting it removes live customizations. Pass `--include-retired` only after the user confirms those targets are being dropped or migrated.
- Never hardcode the SCSS custom-variable prefix; pass `--theme-prefix` only to declare one the user named.
- In Mode B, report classifications as inferred and say the confidence is reduced.
- A project created from a `.wxsp` builds from `Formats\<FormatName>.base\`, not the installation. Differences between `.base` and the installed files are a stale snapshot, not customization. Recommend saving the Stationery again from its design project, then re-auditing.
- `reconcile` needs `git` on `PATH` (it runs `git merge-file`; no repository is required).

## References

| Read | When |
|------|------|
| `references/classification-heuristics.md` | How each override maps to its installed counterpart; customization signals; drift direction; verdict and removal rules |
| `references/known-vs-unknown-baseline.md` | Lock state, Mode A/B, `discover` scoring and confidence, recovering a baseline, retired formats |
| `references/reconcile-guide.md` | `reconcile` actions, merge engine, conflict artifacts, backup and undo |

Related skills: **epublisher** (resolver order, `FormatVersion`, project XML), **reverb2** (`$theme_` prefix and annotation conventions, SCSS layers), **automap** (rebuild after reconciling).

## Requirements

Python 3.10 or later (on Windows, `py -3`). Don't use the Python in an ePublisher installation's `Helpers\` folder; it's for the product, has no pip, and older releases bundle a version below 3.10.
