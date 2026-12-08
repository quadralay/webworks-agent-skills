# Solved Cases

Fixes from real PDF - XSL-FO projects, with the caveats that decide whether
they work.

## Raster Image Scaling and Quality (EPUB2923)

**Symptom:** a raster image scaled down (for example a logo at 20%) is
blurry in print and at zoom.

**Cause:** the Graphic style **Scale %** option (`scale`) resamples the
bitmap at generation time: a 600x400 image at 20% ships as 120x80. On 2025.1
and earlier, the `Frame-Markup-External-Graphic` template in `content.xsl`
discards Width, Height, Content Width, and Content Height for raster images,
so Scale % is the only sizing option that works.

**Fix (2026.1+):** size with Graphic style dimension properties instead of
Scale %. FOP scales the embedded full-resolution original at render time.

- **Content Width / Content Height** as a percentage is relative to the
  image's natural size: `20%` renders it at 20% of its natural dimensions.
- **Width / Height** as a length (for example `1.25in`) scales the image
  proportionally into that box.

**Caveats:**

- Use one mechanism per style. Scale % resamples first and cancels the
  quality gain.
- Explicit dimensions are honored as given: an oversized Width can overflow
  the page, and sizes above natural upscale.
- SVG images have their own sizing path and are unaffected.
- Graphic styles default to JPEG (`format` = `jpeg`, `file-extension` =
  `.jpg`). For screenshots and line art, set **Format** to `png` and
  **Output file extension** to `.png` to avoid JPEG artifacts.
- Per-image sizing from Markdown++: put `<!--style:SmallLogo-->` before the
  image and set the property on that graphic style (markdown-integration
  skill).
- 2025.1 and earlier: Scale %, or a project-level `content.xsl` override
  annotated with EPUB2923.

## Repeating Table Captions Across Page Breaks

**Symptom:** a table's heading row repeats on each continuation page; its
caption appears only on the first.

**Cause:** FOP repeats only `fo:table-header` content. The stock
`content.xsl` emits the caption as a block before `fo:table`. FOP does not
implement `fo:table-and-caption` (it reports an unimplemented feature), so
that is not a route.

**Fix (project-level `content.xsl` override):**

1. Remove the caption block emitted before the table.
2. Emit the header section whenever the table has a caption, even with no
   heading rows.
3. In `Content-TableSection`, emit the caption as the first
   all-column-spanning row of `fo:table-header`: cell background white,
   zero padding, `border-style="hidden"`. Render the caption text with the
   templates the standalone caption used, so its paragraph style carries
   over.

**Caveats:**

- Use `hidden`, not `none`. In the collapsing border model `none` has the
  lowest priority and loses to the header's solid border.
- Guard against empty captions. A caption whose text is all conditioned out
  produces an empty `fo:table-cell`, FOP aborts with
  `"fo:table-cell" is missing child elements`, and that result's PDF is
  not written (silently on 2025.1 and earlier). Render the caption into a
  variable first and emit the row only when the rendered content is
  non-empty. The same buffer-then-emit guard applies to any override that
  wraps generated content in FO structure.
- The repeated caption sits inside the table's outer border.
- Applies to every captioned table; short tables look unchanged.
- Verified on FOP 2.8 (2025.1). FOP 2.11 repeats `fo:table-header` the same
  way.
