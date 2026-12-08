# Reverb 2.0 SCSS Architecture

Sources: `Formats/WebWorks Reverb 2.0/Pages/sass/`, `Pages/*.asp`, `Transforms/sass.xsl`. Where an override file must live and which level wins: epublisher skill, `references/file-resolver-guide.md`.

## Compilation

`Transforms/sass.xsl` compiles every non-partial `Pages/sass/*.scss` separately to `css/<name>.css`. A variable defined in one entry point is not visible in another; each imports its own copy of the partials.

| Entry point | Styles |
|-------------|--------|
| `skin.scss` | Chrome: toolbar, menu/TOC, breadcrumbs, popups (`#popup_div`), splash Groups Grid base rules |
| `webworks.scss` | Content page base: body, links, mini-TOC, Related Topics, search highlight, Groups Grid responsive rules |
| `connect.scss` | Shell (`index.html`) layout, Assistant panel |
| `custom.scss` (2026.1+) | Nothing by default; the user layer |
| `search.scss`, `social.scss`, `print.scss`, `menu_initial_open.scss`, `menu_initial_closed.scss` | Their page or menu state |

`skin.scss` and `custom.scss` import all six partials; `webworks.scss`, `connect.scss`, and `search.scss` import the other five (`_borders` pulls in `_functions`); the rest import fewer or none. Table, list, and paragraph styling for topics comes from the Stationery's styles (`document.css`, `catalog.css`), not from these sheets.

Extra files (for example a `_custom-skin.scss` partial) are compiled in only from `Targets/<Target>/Pages/sass/` and `Formats/WebWorks Reverb 2.0/Pages/sass/`; `sass.xsl` does not scan `.base` or skin plugins for files the format doesn't ship.

## Stylesheet order per page

All `rel="StyleSheet"`, `media="all"` unless noted. Each page links `font-awesome/css/all.min.css` first.

| Template | Published as | Order after Font Awesome |
|----------|--------------|--------------------------|
| `Connect.asp` | `index.html` (setting `connect-entry`) | `connect`, `skin`, `menu_initial_open` or `menu_initial_closed`, `custom` |
| `Page.asp` | topic pages | `catalog`*, `webworks`, `skin`, `social`, `document`*, `print` (`media="print"`), `custom` |
| `Splash.asp` | `splash.html` | `webworks`, `skin`, `social`, `print` (print), `custom` |
| `NotFound.asp` | `not-found.html` | same as Splash |
| `Popup.asp` | popups | `catalog`*, `webworks`, `document`*, `custom` |
| `Search.asp` | `search.html` | `search`, `skin`, `custom` |

\* only when the target generates it.

`custom.css` is last everywhere, so an equal-specificity rule in `custom.scss` beats every stock sheet on every page type, including `@media print` rules over `print.css`. Popups don't load `skin.css`; Connect and Search don't load `webworks.css`.

## Customization layers

| Layer | File | Setup | Reaches |
|-------|------|-------|---------|
| 1. Variable values | Copy of `_colors.scss`, `_sizes.scss`, `_fonts.scss`, `_icons.scss`, `_borders.scss` | Copy the partial, edit values | Every rule that uses the variable |
| 2. `custom.scss` (2026.1+, EPUB2908) | Copy of `custom.scss` | Copy the stock file, add rules below its `@import` block | Every page type, last in the cascade |
| 2a/2b. `_custom-skin.scss` / `_custom-webworks.scss` (convention, any version) | New partials | Copy `skin.scss` / `webworks.scss`, create the partial, append `@import "custom-skin";` / `@import "custom-webworks";` | Only pages that link that sheet |

- Prefer layer 1, then `custom.scss` on 2026.1+. No `Pages/sass/custom.scss` in the installed format means an older format (through 2025.1): use 2a/2b.
- The stock `custom.scss` is comments plus `@import` of `functions`, `colors`, `fonts`, `icons`, `sizes`, `borders`, and emits no CSS. A project copy replaces it entirely: keep the `@import` block, or every variable reference in your rules breaks.
- `custom.css` loads after both `webworks.css` and `skin.css`, so a bare `a { }` there also restyles toolbar links. Scope chrome rules with `.ww_skin_*` classes.
- The 2a/2b split exists because `webworks.css` loads before `skin.css`: content rules go in `_custom-webworks.scss`, chrome rules in `_custom-skin.scss`. The installed entry points have no import hook, so on each upgrade replace the copied `skin.scss` / `webworks.scss` with the new installed version and re-append the `@import` line.
- Don't invent a third custom partial name.

## Partials

| Partial | Holds |
|---------|-------|
| `_colors.scss` | ~276 variables: 6 `$neo_*`, 6 `$_layout_color_*`, component colors |
| `_sizes.scss` | ~150: dimensions, padding, spacing (no font sizes) |
| `_fonts.scss` | ~105: font families, weights, and font sizes |
| `_icons.scss` | ~48: Font Awesome codepoints |
| `_borders.scss` | ~370: border widths, styles, colors, radii |
| `_functions.scss` | 4 functions: `lighten-all`, `darken-all`, `negative-margin`, `indentation-amount-value` |

Groups Grid and Assistant avatar variables (`$splash_groups_*`, `$assistant_avatar_*`): `runtime-rendered-ui.md`.

## Color cascade

`$neo_*` presets → `$_layout_color_1`…`_6` → component variables. Overriding a slot changes every component wired to it; overriding a component variable changes one thing.

| Slot | Preset | Feeds (base format `_colors.scss`) |
|------|--------|------------------------------------|
| `$_layout_color_1` | `$neo_main_color` | Toolbar and tab backgrounds, links, back-to-top, Assistant primary |
| `$_layout_color_2` | `$neo_main_text_color` | Toolbar text and icons, menu text, page and search plain text |
| `$_layout_color_3` | `$neo_secondary_color` | Menu and mini-TOC backgrounds, header and footer text |
| `$_layout_color_4` | `$neo_secondary_text_color` | Breadcrumb text, mini-TOC hover text, lightbox close, no-JavaScript text |
| `$_layout_color_5` | `$neo_tertiary_color` | Header, footer, and breadcrumb backgrounds; popup borders |
| `$_layout_color_6` | `$neo_page_color` | Page, popup, and search backgrounds |

Packaged skins rewire this: they define slots up to `$_layout_color_12`, use their own preset names, and wire components differently (`$toolbar_background_color` is slot 7 in Classic and Corporate, 5 in Metro, 1 in Social). Read the `_colors.scss` that actually resolves before overriding a slot.

## Variable naming convention

A WebWorks convention, not a product rule. It keeps customizations findable on upgrade (`customization-audit` detects the prefix).

- Define each brand value once, at the top of the copied partial, with one project prefix: `$theme_` by default, or a short project tag (`$acme_`). Use the same tag in non-SCSS annotations (`customization-conventions.md`).
- Assign slots and component variables from the prefixed variables, never from another slot, a `$neo_*` preset, or another component variable.
- Don't invent component variables the format doesn't define (there is no `$link_hover_color`; links have `$link_default_color`, `$link_visited_color`, `$link_active_color`). Pass the prefixed variable straight into `darken()` / `lighten()`.

```scss
$theme_primary:      #0052CC;
$theme_on_primary:   #FFFFFF;
$theme_secondary:    #F4F5F7;
$theme_on_secondary: #172B4D;
$theme_tertiary:     #253858;
$theme_page:         #FAFBFC;
$theme_accent:       #0088CC;

$_layout_color_1: $theme_primary;
$_layout_color_2: $theme_on_primary;
$_layout_color_3: $theme_secondary;
$_layout_color_4: $theme_on_secondary;
$_layout_color_5: $theme_tertiary;
$_layout_color_6: $theme_page;

$link_default_color:           $theme_accent;
$toolbar_tab_background_color: darken($theme_primary, 10%);
```

## Packaged skins (`.weplugin`)

The *Skin* target setting (`connect-plugin-skin`) selects a `.weplugin` (a zip) from the format's `WebWorks Reverb 2.0.plugins\skin\` folder: Classic, Corporate, Metro, Neo, Social. Each ships `info.xml` and a full `skin.scss`; all but Neo add `_colors`, `_sizes`, `_borders`, `_fonts`; Corporate and Social add `_icons`; Metro adds `connect.scss`; Corporate adds `Pages/Connect.asp`. A skin's files resolve ahead of project `Formats/` overrides (only `Targets/` beats them), and a skin that ships `connect.scss` has to carry format fixes to that sheet itself.

WebWorks recommends that new projects leave *Skin* unset and customize the format directly with the layers above. To move a project off a skin:

1. Rename the `.weplugin` to `.zip` and extract it.
2. Diff each file against the installed format file; keep only real changes.
3. Copy changed files to `Formats/WebWorks Reverb 2.0/Pages/…` (all targets) or `Targets/<Target>/Pages/…` (one target), restating colors in the prefixed-variable form above. A skin's slot numbers don't match the base format's (see Color cascade).
4. Clear the *Skin* setting.

For a redesign rather than a like-for-like port, deliver three targets: *reference* (old skin, for comparison only), *match* (no skin, reproducing the old look), *no-skin* (no skin, the redesign base).

## Removing redundant overrides

Delete an override that is identical to the installed file (apart from a now-unneeded `@import "custom-*"` line), so the resolver falls through to the installed version:

```bash
diff "<override>/Pages/sass/print.scss" "<VersionRoot>/Formats/WebWorks Reverb 2.0/Pages/sass/print.scss"
```
