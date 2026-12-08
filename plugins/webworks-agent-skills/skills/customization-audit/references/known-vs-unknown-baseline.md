# Known vs. Unknown Baseline

How the audit picks its baseline, how confident it can be, and how to recover a baseline when the fork-point version is gone. Report both axes before any findings.

## Axis 1: Lock State

| `FormatVersion` | `lock` | Baseline the script uses | Upgrade behavior |
|-----------------|--------|--------------------------|------------------|
| `{Current}` (or absent) | `tracking` | `RuntimeVersion` | Builds with whichever installation runs it. An upgrade changes the format files under every override |
| A version, e.g. `2025.1` | `locked` | That version | Builds with that version's side-by-side format library (current installation if it isn't installed). Upgrading means re-pointing `FormatVersion`, which `reconcile` does |

`FormatVersion` semantics are in the epublisher skill (`references/file-resolver-guide.md` § Format Version).

## Where Installed Versions Come From

Each version is a folder under the install root (`C:\Program Files\WebWorks\ePublisher\<version>\`); `discover` considers every folder named like a version. The full installation has `Formats\`, `Adapters\`, and `Helpers\`. Older format libraries hold only `Formats\`:

- The Designer and AutoMap installers also install the three previous releases' format libraries. 2026.1 installs 2023.1, 2024.1, and 2025.1 (`products/Express/ExpressInstaller/NSIS Installer/Include/paths-formats-legacy-shared.json` on the 2026.1 branch).
- The separate **WebWorks ePublisher Legacy Formats** installer adds older versions, back to 9.2.2. Source: `files/webworks/Formats Archive/Formats Legacy/`.

## Axis 2: Baseline Availability

`drift` needs `base-old` (the fork-point version), `base-new` (the upgrade version), and `mine` (the override).

- **Mode A (3-way)**: both versions are installed. `base-old → base-new` is the upstream drift and `base-old → mine` is the customization, annotated or not. `drift` and `reconcile` run in this mode.
- **Mode B (2-way)**: the fork-point version isn't installed, usually from an earlier upgrade that was never reconciled or a build no longer on disk. `enumerate` reports `Baseline: … NOT on disk -> Mode B`. Customizations and drift share the same hunks, so classification relies on the annotation test (`classification-heuristics.md`). Label results as inferred.

A `tracking` project is usually Mode A. Lock state and baseline availability are independent.

## Fork-Point Discovery (`discover`)

`discover` scores each forked text override against every installed version (line-level `difflib` similarity) and aggregates per format, weighted by override line count. The top version is the likely fork-point. Retired formats are marked `RETIRED` and skipped.

Fork-points are per format; overrides for different formats are often forked at different times.

| Confidence | Rule (margin = top score − runner-up; agreement = share of files whose best match is the top version) |
|------------|------|
| `low` | margin < 0.005 (plateau: the files barely changed across those versions), or neither condition below |
| `high` | agreement ≥ 0.75 and margin ≥ 0.02 |
| `medium` | agreement ≥ 0.5 or margin ≥ 0.01 |

Staleness against the lock:

- Fork-point equal to the lock: current.
- Older: the overrides were never re-synced when the lock was bumped, by N installed releases. Pass `--from-version <fork-point>` to `drift` and `reconcile`; using the lock as the base counts the missed changes as customization and produces more conflicts.
- Newer: usually heavy customization skewing the match; treat as indeterminate.

Within one version folder, discovery can't separate builds (an update build replaces the folder). That residual is real drift but isn't recoverable from disk.

## Recovering a Baseline

In order of preference:

1. Install the fork-point version: the Legacy Formats installer for versions older than the three bundled ones.
2. Take the pristine file from the project's version-control history.
3. Run 2-way against the installed version and label the results inferred.

## Retired Formats

`RETIRED_FORMATS` in the script lists WebWorks Help 5.0 and WebWorks Reverb (Reverb 1.x). `cleanup` recommends removing their override folders wholesale, and `discover` and `drift` skip them. `reconcile` deletes a retired-format folder only when no target builds with that format; folders a target still uses are kept and reported under `KEEP` unless you pass `--include-retired`.

Both formats still ship with 2026.1, and the product doesn't mark them retired; the list reflects WebWorks' recommendation to move web help to WebWorks Reverb 2.0. Pass `--include-retired` only after the user confirms the targets using that format are being dropped or migrated.
