# Classification Heuristics

How `audit-overrides.py` matches an override to its installed counterpart and decides what a difference means.

## Override → Installed Counterpart

The script scans every file under the project's `Formats\<scope>\` and `Targets\<TargetName>\` folders and skips `Formats\<FormatName>.base\`. A target folder takes its format from the project's `<Format TargetName= Name=>`. The counterpart is the first existing path below, in resolver order (`Publish/Core/Format/FormatLibraryInfo.cs`, `CreateUriMapper`; `<V>` = `<install-root>\<version>`):

| Override (`<rel>` = path below the scope folder) | Counterpart probed |
|----------|------------|
| `Formats\<FormatName>\<rel>`, `Targets\<TargetName>\<rel>` | `<V>\Formats\<FormatName>\<rel>` |
| `…\Shared\<rest>` under a format or target folder | `<V>\Formats\<FormatName>\Shared\<rest>`, then `<V>\Formats\Shared\<rest>` |
| `…\Helpers\<rest>`, `…\Adapters\<rest>` under a format or target folder | `<V>\Formats\<FormatName>\<dir>\<rest>`, `<V>\Formats\<dir>\<rest>`, then `<V>\<dir>\<rest>` |
| `Formats\Shared\<rel>` | `<V>\Formats\Shared\<rel>` |
| `Formats\Helpers\<rel>`, `Formats\Adapters\<rel>` | `<V>\Helpers\<rel>`, `<V>\Adapters\<rel>` |

A counterpart that exists makes the override a **forked-copy** (it can drift; it gets diffed). Otherwise it is **net-new** (custom partial, asset, or cruft; it can't drift). Older version folders installed side by side hold only `Formats\`, so `Helpers\` and `Adapters\` overrides are net-new against them.

`Formats\Shared\`, `Formats\Helpers\`, and `Formats\Adapters\` are resolver levels, not formats, so `cleanup` never reports them as orphans. Plugin folders (`Plugins\`) are not audited.

## Customization Signals

A difference counts as intentional when any of these fire:

1. **Annotation marker** on the line: a regex from `--annotation-pattern` (default `\bEPUB\d+\b`, `\bWEBWORKS\b`). Add the project's own tag; the tagging convention is in the reverb2 skill (`references/customization-conventions.md`).
2. **SCSS prefix**: custom variables are those defined in the override but not the baseline. Their most common prefix (text before the first `_`) is the project's convention. `--theme-prefix` declares an expected prefix; added variables outside it are reported as off-prefix.
3. **Fork-point diff**: with no marker or prefix, diff against the version `discover` finds (`known-vs-unknown-baseline.md`). Whatever differs is the customization.

**Annotation test** (decisive in Mode B, where a 2-way diff can't tell an addition from an upstream removal): annotated divergence is a customization; unannotated divergence is probable drift. Check git history before deciding.

## Drift Direction

Orientation: baseline (`base`) vs override (`mine`).

| Finding | Lines | Meaning |
|---------|-------|---------|
| Positive drift | in `base`, not in `mine` | Upstream added something after the fork. `audit` flags it at 25+ such lines when they outnumber the added lines |
| Negative drift | in `mine`, not in `base`, unannotated, referencing something `base` no longer defines | Code upstream removed |
| Customization | in `mine`, not in `base`, annotated or under the project prefix | Intentional |

`audit`'s dangling-reference check collects every `wwpage:attribute-*="<value>"` in override `.asp`, `.html`, `.htm`, and `.xsl` files. A value that appears nowhere in the baseline (the override formats' folders plus `Formats\Shared\`) or in an override `.fti` is reported: `NEGATIVE DRIFT` when unannotated, `UNDEFINED CUSTOM` when annotated.

SCSS: a variable defined in the baseline file but not in the override is `BUILD-BREAK RISK`. A net-new partial (`_name.scss`) that no override `@import`s or `@use`s has no effect. For `_custom-skin.scss` and `_custom-webworks.scss` whose entry point (`skin.scss`, `webworks.scss`) isn't overridden, `audit` reports `INCOMPLETE TEMPLATE`.

## 3-Way Verdicts (`drift`)

Inputs: `base-old` (`--from-version`), `base-new` (`--to-version`), `mine`. Changed line regions are compared:

| Verdict | Condition |
|---------|-----------|
| `redundant` | No upstream change and no customization |
| `in-sync` | No upstream change; customized |
| `fast-forward` | Upstream changed; not customized |
| `auto-mergeable` | Both changed, in disjoint regions |
| `manual-merge` | A customized region overlaps an upstream change |

An override whose counterpart is missing in `base-new` is listed as dropped upstream. Confirm it is still needed.

## Removal Rules (`cleanup`)

| Category | Rule |
|----------|------|
| `retired-format` | Format folder, or target folder whose format, is in `RETIRED_FORMATS` (WebWorks Help 5.0, WebWorks Reverb). Whole folder. See `known-vs-unknown-baseline.md` § Retired Formats |
| `orphan-target` | `Targets\<name>\` with no target of that name in the project |
| `orphan-format` | `Formats\<name>\` used by no target (resolver levels excepted) |
| `duplicate-backup` | Net-new file, unreferenced, whose name matches `CRUFT_NAME_PATTERNS` (`orig`, `_old`, `backup`, `copy`, `with_version`, `good_`, 4+ digits, `NG` prefix, …) or which is a decorated variant of a sibling (`Footer_orig.asp` → `Footer.asp`, `splash_2019.gif` → `splash.gif`). A sibling variant is high confidence; a name match alone is medium |
| `redundant-override` | Forked-copy identical to its baseline after line-ending normalization |

A file is referenced, and never cruft, when its name appears in any override `.asp`, `.html`, `.htm`, `.xsl`, `.scss`, `.css`, or `.js`, in a SCSS `@import`/`@use`, or anywhere in the project file (logo and splash settings). Variant matching uses affix stripping and prefix-plus-separator, not substring, so `CompanyColorLogo.png` is not a variant of `logo.jpg`.

## Line Endings

The script normalizes CRLF/CR to LF before every diff, fingerprint, and merge. A raw diff of a CRLF override against an LF baseline reads as 100% changed. Keep the normalization in any extension.
