# Reverb 2.0 Customization Conventions

WebWorks conventions for keeping project overrides findable on upgrade, plus the `locales.xml` upgrade procedure. The SCSS counterpart (prefixed variables) is in `scss-architecture.md` § Variable naming convention.

## Annotate non-SCSS overrides

Mark every project change in an overridden non-SCSS file with a comment carrying one short, stable project tag, the same tag the SCSS prefix uses, so one search finds every deviation:

| File type | Comment | Example |
|-----------|---------|---------|
| XML (`locales.xml`, configuration) | `<!-- TAG -->` or `<!-- TAG - description -->` | `<!-- ACME - expanded stop words -->` |
| ASP / HTML templates (`Connect.asp`, `Page.asp`) | `<!-- TAG -->` | `<!-- ACME -->` |
| SCSS | Prefixed variable | `$acme_primary` |

```bash
grep -rn 'ACME' Targets/ Formats/
```

Use a tag the team recognizes for a customer project (`ACME`), or `THEME`/`CUSTOM` for an internal one. `customization-audit` treats lines carrying `EPUB<n>` or `WEBWORKS` as annotated by default; pass the project tag with `--annotation-pattern`.

## `locales.xml` on upgrade

The installed strings and search settings are `Formats/Shared/common/locale/locales.xml`: per `<Locale>`, `<Strings>` (`<String name value>`), `<Index>` sections, and `<Search>` (`<MinimumWordLength>`, `<StopWords>`, `<Synonyms>`). A project overrides it in one of two places, with different upgrade behavior (`Formats/Shared/common/locale/select.xsl`):

| Override | Effect | On upgrade |
|----------|--------|------------|
| `Transforms/locales.xml` under `Targets/<Target>/` or `Formats/WebWorks Reverb 2.0/` | The matching `<Locale>` replaces the installed one; any `<String>` it lacks is filled from the installed file | New strings arrive automatically. New `<Index>` or `<Search>` content does not: diff those sections against the new installed file |
| `common/locale/locales.xml` at a `Shared` level (usually `Formats/Shared/`; the `wwtransform:` order is in the epublisher file-resolver guide) | Replaces the installed file outright; no fill-in | Rebase: copy the new installed file, re-apply the annotated changes |

A locale in a `Transforms/locales.xml` override (matched by name, then language) replaces the installed locale; there is no per-element merge beyond the `<String>` fill-in, and a `<String>` whose name the installed file doesn't define is dropped. Before preserving a string that looks untranslated, check it was deliberate; it may be a gap from an earlier translation pass. No override means nothing to do.

## Overrides that go inert (2026.1+)

| Override | What changed | Instead |
|----------|--------------|---------|
| `Pages/images/splash.png` | No template references it (EPUB2907); still resolves and copies, never renders | Override `Pages/Splash.asp`, or restyle the Groups Grid (`runtime-rendered-ui.md`) |
| `Pages/Splash.asp` copied from an older format (through 2025.1) | Has no `<nav id="splash_groups">`, so the Groups Grid never appears | Re-base on the current `Splash.asp`; `lint-output.py` flags it (`splash-groups-container`) |
| Copied `skin.scss` / `webworks.scss` that only add an `@import "custom-*"` line | Still works; `custom.scss` needs no entry-point copy | Move the rules to `custom.scss` and delete the copies |
