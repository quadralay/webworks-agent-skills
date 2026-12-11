# Runtime-Rendered UI Surfaces

> **Applies to ePublisher 2026.1 and later.**

The splash Groups Grid, the Assistant avatar, and the Assistant's load states have no markup in any template: the template ships an empty container and JavaScript builds the DOM. Read `Pages/scripts/connect.js`, `page.js`, and `assistant.js`, and style through the `ww_skin_*` hooks below.

## Splash Groups Grid (EPUB2907)

A grid of entry-point cards on the splash page, one per top-level entry of the help's TOC. It replaced the static splash image.

`Pages/Splash.asp` has no image or logo block; the grid region is one container:

```html
<nav id="splash_groups" class="ww_skin_splash_groups"
     aria-label="Groups" wwpage:attribute-aria-label="groups-grid-label">&#160;</nav>
```

The label comes from the `GroupsGridLabel` locale string.

| Step | Where |
|------|-------|
| Wait for `Parcels.loaded_all` (flushing deferred loading), re-check the splash is still shown | `Connect.SplashGroupsSchedule` (`connect.js`) |
| Walk the master TOC (`#toc_content`: the `#parcels` skeleton with each loaded parcel's TOC grafted in); one card per top-level `<li>`, its direct child entries as member links | `Connect.SplashGroups_CollectData` |
| Post titles and hrefs (never markup) to the splash iframe | message `splash_groups_data` |
| Build the DOM, validate hrefs (`Message.IsSafeURL`), route clicks through `Page.InterceptLink` | `Page.SplashGroupsRender` (`page.js`) |

- The grid follows the merge hierarchy: a Merge Settings container becomes a card listing its groups; a top-level group becomes a card listing its first TOC level. A title without its own link falls back to the first descendant link; a card with no reachable link is dropped.
- The parcel TOC data is emitted when `toc-generate` is true **or** `show-first-document` is not true (`Transforms/parcel.xsl`), so the grid works with the Menu TOC off; only TOC off *and* splash bypassed omits it.
- A federated shell gets its cards the same way, client-side from the composed `#parcels` manifest.
- Responsive classes are mirrored from the Connect frame (`Connect.SplashGroupsPostLayout` → `splash_groups_layout` → `Page.SplashGroupsApplyLayout`): desktop `layout_wide`; mobile landscape `layout_narrow`; mobile portrait `layout_narrow layout_tall`.

| Element | Class |
|---------|-------|
| Container `<nav>` | `ww_skin_splash_groups` |
| Grid `<ul>` | `ww_skin_splash_groups_grid` |
| Card `<li>` | `ww_skin_splash_group_card` |
| Card body `<div>` (padding, accent keyline) | `ww_skin_splash_group_card_inner` |
| Card title `<div>` (wraps `<a>` or `<span>`) | `ww_skin_splash_group_card_title` |
| Member `<ul>` | `ww_skin_splash_group_card_members` |

Base rules: `skin.scss` § *Splash - Groups Grid*; responsive rules: `webworks.scss` § *Splash - Groups Grid responsive layout*. Hover transitions are off under `prefers-reduced-motion: reduce`.

| Partial | Variables |
|---------|-----------|
| `_sizes.scss` | `$splash_groups_padding`, `$splash_groups_padding_narrow`, `$splash_groups_grid_gap`, `$splash_groups_grid_gap_narrow`, `$splash_groups_card_min_width`, `$splash_groups_card_padding`, `$splash_groups_card_border_radius`, `$splash_groups_card_accent_height`, `$splash_groups_member_link_padding` |
| `_colors.scss` | `$splash_groups_card_background_color`, `$splash_groups_card_border_color`, `$splash_groups_card_border_color_hover`, `$splash_groups_card_accent_color`, `$splash_groups_card_title_text_color`, `$splash_groups_card_title_text_color_hover`, `$splash_groups_card_member_text_color`, `$splash_groups_card_member_text_color_hover` |
| `_borders.scss` | `$splash_groups_card_border_style`, `$splash_groups_card_border_width` |
| `_fonts.scss` | `$splash_groups_card_title_font`, `$splash_groups_card_title_font_size`, `$splash_groups_card_title_font_weight`, `$splash_groups_card_member_font`, `$splash_groups_card_member_font_size` |

Anything else goes in `custom.scss` (`scss-architecture.md`).

**Upgrades.** No template references `Pages/images/splash.png` any more, though the file still ships, so a project override of it is silently inert; override `Splash.asp` or restyle the grid instead. A `Splash.asp` override copied from an older format (through 2025.1) has no `#splash_groups`, so the grid never renders; `lint-output.py` reports it as `splash-groups-container`.

## Assistant avatar (EPUB2911)

`avatar_url` from the WebWorks Platform's public assistant payload is stored by `Assistant_UpdateAssistantData`. `Assistant_GetAvatarImageUrl` accepts only absolute `http(s)` URLs; anything else shows the Font Awesome icon. `Assistant_RenderAvatar` fills every assistant-side slot (welcome screen, message rows, thinking, error, latest-response, streaming, thread-list header); the user slot is unchanged.

```html
<div class="ww_skin_assistant_avatar"><i class="fa"></i></div>
<div class="ww_skin_assistant_avatar ww_skin_assistant_avatar_has_image">
  <img class="ww_skin_assistant_avatar_image" alt="" src="…" onerror="Assistant_HandleAvatarImageError(this)">
</div>
```

A failed image falls back to the icon and latches (`Assistant.assistant_avatar_unavailable`) until a payload brings a different `avatar_url`.

| Class | Role |
|-------|------|
| `ww_skin_assistant_avatar` | Fixed-size slot (2rem; 4rem on the welcome screen; 3rem in `.ww_skin_assistant_info`), `overflow: hidden` |
| `ww_skin_assistant_avatar_has_image` | Added only when an image renders |
| `ww_skin_assistant_avatar_image` | The `<img>`: fills the slot, `object-fit: cover`, `border-radius: inherit` |

Sizing and cropping: `connect.scss`. Icon colors: `$assistant_avatar_background_color`, `$assistant_avatar_icon_color` (`_colors.scss`); icon: `$assistant_avatar_icon` (`_icons.scss`); applied in `skin.scss`. A skin that ships its own `connect.scss` (Metro) needs these rules in its copy.

## Assistant load states (EPUB2966)

The Assistant tab exists only when the target has Assistant generation on (`connect.xsl`); otherwise no panel or `assistant.js` is emitted. It also needs an Assistant ID set (through 2026.1).

**Which Assistant and Platform (2027.1+).** Served help requests `_ww/output.json` beside the Connect page once per page load (`Assistant_LoadOutputSettings`: same origin, the page's cookies, abandoned after 10 seconds); `Assistant_IsLocalPreview` pages don't ask. Only a 200 JSON object whose `platform_url` is an https origin decides: `platform_url` replaces `ASSISTANT_API_BASE_URL`, a non-null `assistant_id` replaces the generated `#ai_assistant_id`, and a null one removes the AI tab. Any other answer (a WebWorks Platform Output answers; other hosts give a 404) leaves the generated ID and `https://platform.webworks.com`, and served help with no generated ID then removes the tab. The tab is hidden until the answer; the sidebar's first draw waits for it at most one second (`Connect.InitAssistantTab`), and a later answer only adds the tab.

**Unavailable notice.** When the Platform refuses or can't be reached, the tab shows *Assistant Unavailable* instead of the chat.

- (2027.1+) Readers see "The assistant is unavailable right now." for every load failure, and the same line in the chat when a send gets a 403. `Assistant_UnavailableReason` sends the reason to `console.error`, naming the Platform host: `No Assistant <id> exists on <host>.` (404), `<host> refused Assistant <id> for <site>: <Platform message>` (403: not in deployment, or origin not allowed), an answer that isn't an Assistant, another HTTP status, or `<host> could not be reached.` A local preview also shows the reason under the line. The loading and unavailable states are announced through one visually hidden `role="status"` region (`ww_skin_assistant_status`).
- (through 2026.1) `Assistant_UnavailableMessage` picks the text: the Platform's wording for a 403, "This assistant could not be found. The Assistant ID may be incorrect." for a 404, and "The assistant is unavailable right now." otherwise.

`Assistant_ShowUnavailableState` uses existing classes: `ww_skin_assistant_loading_container`, `ww_skin_assistant_welcome_title`, `ww_skin_assistant_error_message`.

**Preview only.** On a `file:` page or a loopback host (`localhost`, `*.localhost`, `127.x.x.x`, `[::1]`, `0.0.0.0`; `Assistant_IsLocalPreview`), when there is no Assistant ID or the Platform fetch fails, the tab shows a placeholder marked "Preview only" that answers locally and sends nothing. A 404 shows the unavailable notice with its reason instead (2027.1+). The Platform serves an Assistant only to its Origin Domains, so this is expected in local browser tests; test the real Assistant from an Origin Domain.

**Storage notice (EPUB3084, 2026.1.4787+).** When conversations can't be saved, "Conversations are not being saved in this browser." appears under the message box (`Assistant_RenderStorageNotice`; class `ww_skin_assistant_storage_notice`, styled in `connect.scss`). Before showing it, the runtime deletes and recreates (version 1) a conversation database that lacks its `threads` store, and waits at most 5 seconds for storage. The search cache (`idb-cache.js`) recovers the same way and disables itself for the session if opening takes over 5 seconds. Older output gets the repair only when regenerated.

**Links in answers** are routed by `connect.js` (`Connect.InitAssistantLinkInterception`): hash links and links into the help navigate in place; other links open in a new tab with `noopener`; a link with its own `target` is left alone.
