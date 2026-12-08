# Apache FOP Compile Engine

How the Compile pipeline turns a stitched `.fo` into a PDF. Source:
`Formats/PDF - XSL-FO/Transforms/compile.xsl`, which
`compile-{document,group,project}.xsl` include.

## Invocation

For each stitched `.fo`, `compile.xsl`:

1. Resolves Java with `wwenv:JREHome()`: the highest-version JRE registered
   under `HKLM\SOFTWARE\JavaSoft`, falling back to the highest registered
   JDK. ePublisher does not bundle Java.
2. Resolves `wwhelper:apache-fop-<version>` (FOP_HOME) and
   `wwhelper:apache-fop-<version>.xconf`, converting all paths to short
   (8.3) form.
3. Writes `<file>.fo.bat` beside the stitched `.fo` and runs it:

   ```bat
   set CLASSPATH=%FOP_HOME%\build\*;%FOP_HOME%\lib\*
   "%JAVA_HOME%\bin\java.exe" -Denv.windir=%WINDIR% <memory-opts> ^
     -Dorg.apache.commons.logging.Log=org.apache.commons.logging.impl.SimpleLog ^
     -Dorg.apache.commons.logging.simplelog.defaultlog=INFO ^
     org.apache.fop.cli.Main -c <xconf> -fo <file>.fo -pdf <out>.pdf
   ```

4. Deletes the batch file, whatever the outcome.

- Memory options (`wwenv:JavaBits()`): 64-bit `-Xms512M -Xmx4g`; 32-bit
  `-Xms128M -Xmx1024M`.
- The batch file is written in `Windows-1252`, or `Shift_JIS` when the UI
  locale is Japanese. Short paths keep other characters out of it.

## FOP Version per Release

`compile.xsl` hard-codes the helper name, so the FOP version follows the
ePublisher release, and a `compile.xsl` override pins the version it names:

| ePublisher | FOP helper |
|------------|------------|
| 2011.2–2013.1 | `apache-fop-1.0` |
| 2013.2–2014.1 | `apache-fop-1.1` |
| 2015.1–2020.x | `apache-fop-2.0` |
| 2021.1 | `apache-fop-2.6` (EPUB1715) |
| 2022.1–2025.1 | `apache-fop-2.8` (EPUB2446) |
| 2026.1 | `apache-fop-2.11` (EPUB2786) |

The installer ships every helper side by side in `Helpers/`
(`apache-fop`, `apache-fop-1.0`, `-1.1`, `-2.0`, `-2.6`, `-2.8`, `-2.11`,
each with its `.xconf`). An old pinned override keeps building after an
upgrade, silently on the old engine. On upgrade, diff the override against
the new installed `compile.xsl` and re-apply the customization on top.

## Configuration and Fonts

FOP reads `apache-fop-<version>.xconf` from the `Helpers/` root (beside the
FOP directory, not inside it). Font discovery, glyph coverage, bold/italic
synthesis, and CJK output all depend on what the xconf exposes, not on
which fonts Windows renders with.

A project can override the xconf (or the whole FOP directory) without
touching the installation; the levels are in the epublisher skill's
[`file-resolver-guide.md` § Helpers](../../epublisher/references/file-resolver-guide.md#helpers).

Prefer a project-level xconf copy, or changing the style's font to one FOP
already resolves, over editing the installation's xconf. That edit affects
every project on the machine and is lost on upgrade.

Font symptoms:

- `Font "X,normal,700" not found. Substituting with "any,normal,700".`:
  the style names a font FOP cannot resolve. Fix the style's font family or
  the xconf.
- Glyphs render as `.notdef` (blank or box): the resolved font lacks them.
  Symbol-font characters (mu, Delta, radical) did this until the xconf
  mapped the Symbol family to `seguisym.ttf`: fixed in 2026.1 (EPUB2811),
  backported to 2025.1's `apache-fop-2.8.xconf` (EPUB2812).
- xconf font syntax differs across FOP 1.x and 2.x; use the Apache FOP
  documentation for the version in play.

## Reading FOP Output

FOP writes all console logging to stderr, including `[INFO]`, so stderr
content alone is not a failure signal.

- **2026.1+**: when FOP exits 0, lines matching `[WARN]`, `[ERROR]`,
  `[FATAL]`, `SEVERE`, or `Exception` log as build Warnings and the rest as
  Messages (EPUB2858). An exit 0 with no PDF logs the build error
  `Apache FOP completed but the PDF file was not created: <path>` (EPUB2926).
- **2026.1.next+**: a failed FOP run logs the build error
  `Apache FOP failed with exit code <n>. PDF file was not generated: <path>`,
  including when FOP leaves a partial PDF behind, and logs the full
  transcript at Warning (EPUB3113).
- **2026.1+, through 2026.1.4788**: the FOP batch file always exits 0, so a FOP
  failure is caught only when the PDF is missing. A partial PDF counts as
  success; the only evidence is the `[ERROR]`/`SEVERE`/`Exception` Warnings.
- **Through 2025.1**: a FOP failure is not an error. The build reports
  success with that result's PDF missing, and the whole stderr transcript
  logs as Warnings even on success, so `[INFO]` lines show up as warnings.

A project that overrides `compile.xsl` keeps the always-exit-0 behavior until
its override ends the batch text with `exit /b %ERRORLEVEL%` in place of
`exit errorlevel`, which cmd runs as `exit 0`.

Find the **first** `[ERROR]`/`SEVERE`/`Exception` line; later ones are
usually cascade.

| Message | Meaning | Fix |
|---------|---------|-----|
| `ValidationException`, "is not a valid child", "is missing child elements" | Stitched FO violates the FO content model, e.g. an empty `fo:table-cell` from an override meeting an empty source paragraph | Fix the emitting template; diff the override against the installed file |
| `PropertyException`, "Invalid property value" | A style property emitted a value FOP rejects | Trace the named property to its Style Designer value |
| `OutOfMemoryError` | Heap exhausted on a large result | 64-bit Java; split the result; raise `-Xmx` in a `compile.xsl` override as a last resort |
| Font substitution | See Fonts above | Style font family or xconf |
| `FileNotFoundException` on an image | Image the FO references is missing | Check the image pipeline output in Data; by-reference vectors point at the originals |

A real instance of the first row:
`org.apache.fop.fo.ValidationException: "fo:table-cell" is missing child
elements. Required content model: marker* (%block;)+`.

## Manual Re-run

The batch file is gone after the build, but the stitched `.fo` stays in the
Data directory. Rebuild the command from the same pieces:

```bat
set JAVA_HOME=<registered JRE or JDK home>
set H=C:\Program Files\WebWorks\ePublisher\<version>\Helpers
set FOP_HOME=%H%\apache-fop-<v>
set CLASSPATH=%FOP_HOME%\build\*;%FOP_HOME%\lib\*
"%JAVA_HOME%\bin\java.exe" -Xmx4g org.apache.fop.cli.Main ^
  -c "%H%\apache-fop-<v>.xconf" -fo "<data>\<stitched>.fo" -pdf "%TEMP%\test.pdf"
```

Use the FOP version and xconf the target's effective `compile.xsl` and
`Helpers/` resolution select (check for overrides first). Bisect by editing
a copy of the `.fo`, then carry the fix back to the style or template that
generated it; never ship an edited `.fo`.

## Overriding compile.xsl

Reasons: Java memory, extra FOP CLI options (PDF/A, accessibility), or
pinning a FOP version around a rendering regression. Costs: the override
freezes the FOP version, the invocation, and the log handling at the copy's
release, so a copy from an older format (through 2025.1) also brings back
the silent-failure behavior.
Annotate with the ticket number, keep the delta minimal, re-base on every
upgrade.
