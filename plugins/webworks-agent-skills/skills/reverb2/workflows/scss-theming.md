# Workflow: SCSS Theme Customization

Facts behind each step: `references/scss-architecture.md`. Splash page or Assistant avatar (2026.1+): `references/runtime-rendered-ui.md` first; those are styled through variables and `.ww_skin_*` classes, not template edits.

## 1. Pick the layer

| Request | Layer |
|---------|-------|
| Brand colors, sizes, fonts, icons, borders | 1: copy the partial, edit values |
| Structural CSS, 2026.1+ | 2: `custom.scss` |
| Structural CSS, through 2025.1 (no `Pages/sass/custom.scss` installed) | 2a `_custom-skin.scss` (chrome) / 2b `_custom-webworks.scss` (content) |
| Move off a packaged skin | `scss-architecture.md` § Packaged skins |
| Show current values | Step 3 only |

## 2. Pick the override root

- One target: `<project>/Targets/<Target>/`
- All Reverb 2.0 targets: `<project>/Formats/WebWorks Reverb 2.0/`

If the target selects a skin (*Skin* / `connect-plugin-skin`), a Formats-level copy of a file the skin also ships is ignored; use the Targets level or clear the skin.

## 3. Read the current values

```bash
python scripts/extract-scss-variables.py <project-dir> neo --target <Target> --version-root <VersionRoot>
# categories: neo, layout, colors, toolbar, header, footer, menu, page, search, link, sizes, all
```

It reads `_colors.scss` (`_sizes.scss` for `sizes`) from the first of `Targets/<Target>/`, `Formats/WebWorks Reverb 2.0/`, `.base`, and the installation. It does not read a selected skin; read the skin's partials directly. For `_fonts`, `_icons`, `_borders`, read the resolved file.

## 4. Copy the source file

Copy from the format library the project builds with (`resolve-version-root.py` in the epublisher skill finds it) to the same relative path under the override root, e.g.:

```bash
cp "<VersionRoot>/Formats/WebWorks Reverb 2.0/Pages/sass/_colors.scss" "<override>/Pages/sass/_colors.scss"
```

Layer 2a/2b: copy `skin.scss` or `webworks.scss`, create the `_custom-*.scss` partial beside it, and append `@import "custom-skin";` or `@import "custom-webworks";` as the last line.

## 5. Edit

- Layer 1: prefixed brand variables at the top, then slot and component assignments (`scss-architecture.md` § Variable naming convention).
- Layer 2: rules below the kept `@import` block, chrome scoped with `.ww_skin_*`:

```scss
@import "functions";
@import "colors";
@import "fonts";
@import "icons";
@import "sizes";
@import "borders";

.ww_skin_search_input { width: 300px; }

@media print {
  .ww_skin_page_toolbar { display: none; }
}
```

Find selectors in the installed `skin.scss` / `webworks.scss` or the published CSS.

## 6. Rebuild and verify

Rebuild the target (automap skill), then run `workflows/output-linting.md` and `workflows/browser-testing.md`. Check `Logs/<Target>/generate.log` for SCSS compile messages. Finally delete any copied file that still matches the installed one (`scss-architecture.md` § Removing redundant overrides).
