# Reconcile Guide

`reconcile` applies the `cleanup` and `drift` findings: it deletes removals, 3-way merges auto-mergeable overrides, writes side-by-side artifacts where it can't merge, and re-points a locked `FormatVersion`. It is the only command that writes.

```bash
py -3 scripts/audit-overrides.py reconcile --project "C:\proj\my.wep" --to-version 2026.1           # dry run
py -3 scripts/audit-overrides.py reconcile --project "C:\proj\my.wep" --to-version 2026.1 --apply   # write
```

## Safety

- Without `--apply`, it prints the plan (merge and conflict counts come from a real `git merge-file` run) and writes nothing.
- With `--apply`, each file or folder is copied to `--backup-dir` (default `<project dir>\.reconcile-backup-<to-version>`) just before it is merged or deleted, and so is the project file before `FormatVersion` is re-pointed. Conflict artifacts are written beside the untouched override and have no backup. `reconcile-manifest.json` there records each action's `op`, `target`, `backup`, and `result`.

## Actions

| Finding | Action |
|---------|--------|
| `retired-format`, no target uses the format | Delete the folder |
| `retired-format`, a target still uses the format | Keep the folder and list it under `KEEP` (`keptRetired` in JSON); `--include-retired` deletes it (SKILL.md § Rules) |
| `orphan-target`, `orphan-format` | Delete the folder |
| `duplicate-backup` | Delete the file |
| `redundant` / `redundant-override` | Delete the override |
| `fast-forward` | Delete the override so it resolves to the new version |
| `in-sync` | None |
| `auto-mergeable` | 3-way merge in place |
| `manual-merge`, or a merge `git` reports as conflicting | Conflict artifacts |
| Project is `locked` | Set `FormatVersion` to `--to-version` |

Files inside a folder being deleted, and overrides in retired formats, are skipped. `--skip-removals` (skips the delete rows, including `redundant`; `fast-forward` drops still run), `--skip-merge`, and `--skip-lock-bump` turn categories off. `--include-retired` turns on deleting retired-format folders that targets still use.

## Merge

`git merge-file -p --diff3 mine base new`, on standalone files (no repository needed; `git` must be on `PATH`):

- `mine`: the override
- `base`: `--from-version` (default: the project's baseline; see SKILL.md § Baseline). For a stale project, pass the fork-point from `discover`
- `new`: `--to-version`

Inputs are normalized to LF first and merged output is written as LF. `git`'s result wins: an `auto-mergeable` file that `git` finds conflicting becomes a conflict, so a customization is never overwritten.

## Conflict Artifacts

The override stays unchanged and four files are written beside it:

```
Footer.asp                     # override, unchanged
Footer.asp.reconcile-base      # --from-version file
Footer.asp.reconcile-mine      # override, LF-normalized
Footer.asp.reconcile-new       # --to-version file
Footer.asp.reconcile-merged    # 3-way merge with <<<<<<< / ||||||| / >>>>>>> markers
```

Edit `Footer.asp` using `.reconcile-merged` (or diff `.reconcile-mine` against `.reconcile-new`), then delete the four `.reconcile-*` files. An apply run ends by listing every file that needs this.

## Undo

Copy each `backup` path in `reconcile-manifest.json` back to its `target`, restore deleted folders from their backups, and for `repoint-lock` restore the backed-up project file. Delete any `.reconcile-*` artifacts.
