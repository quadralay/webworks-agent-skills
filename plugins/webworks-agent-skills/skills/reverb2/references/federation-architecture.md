# Federated Parcel Composition: What It Leaves in the Output

> **Applies to ePublisher 2026.1 and later.**

What a federated Reverb 2.0 site looks like when you inspect, lint, or browser-test it. The `.wacj` grammar, Automatic/Custom modes, deploy scope, destinations, output target selection, and compose log messages are in the automap skill's `references/composition-jobs.md`; this file doesn't repeat them.

Help topics and customer-facing text use the user terms (*shared destination*, *deployed record*); see the epublisher skill's `product-foundations.md` § Naming and Terminology.

## Descriptor files in build output

| File | Written | Contents |
|------|---------|----------|
| `wwcomposition-shell.xml` (output root) | Every build | Entry file, cache-key inputs, splice anchor, compose parameters, and a `Sitemap` element with the shell target's Sitemap Base URL (`baseURL`) |
| `<Group Dir>/wwcomposition.xml` | Per group, unless Generate Groups is off or there are no groups | Decoded group name, GroupID, title, URL-encoded entry and index-chunk hrefs, generation hash, a `url_maps` slice, and optionally a `MergeSettings/Container` chain |
| `<Group Dir>/wwcomposition-manifest.html` | Same | The group's `#parcels` `<li>` fragment, byte-identical to that build's own `index.html` leaf |

Source: `Transforms/descriptor.xsl`. In a standalone site these files are inert, not defects.

## Shell outputs

A build is a shell (full chrome, empty `#parcels` `<ul role="tree">`, no group files) when the project has no document groups, or when the target's Generate Groups setting (`connect-groups-generate`) is off. Then it emits no parcel units, pages, group CSS, search or landmark chunks, per-group sitemaps, or companion PDFs, and `url_maps.xml` has an empty TopicMap. A shell loads without errors with zero parcels.

## The composed mirror

- `#parcels` leaves come from different builds: `group:<GroupID>` ids share no sequence across parcels. A container `<li>` (from `.wacj` `<TOC>` nesting or a declared container) has id `group:` plus its descendants' GroupIDs joined with `:`. `data-group-title` holds the group title.
- The site cache key (the `?v=` on chrome resources) is a hash of the shell's generation hash and the sorted (GroupID, parcel hash) pairs (`CompositionEngine.cs`). It changes when the shell, the composed set, or a parcel changes, not on every compose. Each parcel's own pages keep their build's hash, so mixed hashes across parcels are correct.
- Root `sitemap.xml` and `url_maps.xml` are recomposed over the deployed parcels. `sitemap.xml` is a sitemap index of absolute URLs under the shell's Sitemap Base URL; it is empty when the shell record has no `baseURL` (compose warns; see composition-jobs § Compose Errors and Warnings).
- **Linting:** check GroupID consistency per parcel slice only. Each manifest leaf is a byte copy of its parcel's own fragment, so leaf-versus-parcel consistency still holds per group.

## Placement in the composed TOC

For each group, the first rule that applies wins:

| Rung | Rule | Declared in |
|------|------|-------------|
| 1 | The composition places it (top level or inside `<TOC>` containers) | `.wacj` `<MergeSettings>` |
| 2 | The group's own declared container chain, nested at top level | `wwcomposition.xml` `MergeSettings/Container` |
| 3 | Appended in discovery order: descriptor group title, then decoded group name | — |

Rung 2 applies only to groups the composition doesn't name (Automatic mode, or Custom with discovery). When rung 1 overrides a declared container the log says so at Info: `Group 'X': merge settings placement overrides its declared container 'Guides/Install'.` Groups placed by their own declaration are reported per container: `'Parcel A', 'Parcel C': placed by their declared merge settings into container 'Guides'.`

**Declaring a container.** The descriptor records the target's explicit Merge Settings container chain, outermost first:

```xml
<wwcomposition:MergeSettings>
  <wwcomposition:Container name="Guides"/>
  <wwcomposition:Container name="Install"/>
</wwcomposition:MergeSettings>
```

Author it as a `<TOC>` wrapping the group's `<MergeGroup>` in the target's `FormatConfiguration/MergeSettings` (`.wep`/`.wrp`), or as `<MergeSettings>` on a `.waj` `<Target>`. A target without explicit Merge Settings declares nothing and its descriptor has no `MergeSettings` element.

**Merging.** Containers are created on demand and merged by name at each level; a declared name also merges with a same-level `.wacj` container whose `name` or `title` matches. Order is deterministic: discovered parcels append in discovery order, a container sits where its first member placed it, and in hybrid mode discovered groups append after the declared spec.

**Containers are not groups.** `<TOC name>` declares a container; `<Group name>` places a group, which must have deployed output. Listing a declared container as a `<Group>` is diagnosed:

```
'Guides' is a placement container declared by deployed groups ('Parcel A', 'Parcel C'),
not a group; omitted. To place those groups, add them directly where you want them.
A group placed by this composition overrides its declared container.
```

**Placement problems fall back to the top level and never fail the compose** (Warn):

| Situation | Log line |
|-----------|----------|
| Declared container with an empty name | `Group 'X' declares a placement container with an empty name; placed at the top level instead.` |
| Declared container collides with a same-level group | `Group 'X' declares placement container 'Guides', which collides with a group of that name; placed at the top level instead.` |
| Declared chain lands beside a container named like the group | `Group 'X' declares a placement that collides with a container of the same name; placed at the top level instead.` |
| A spec container ends up empty | `Container 'Guides' contains no groups to compose; omitted.` |

`Group 'X'` reads `Member 'M'` (or `Member 'M' group 'X'`) when the host job maps the group to a composition member. Treat these as TOC-shape questions, not broken builds.

## Runtime tolerance

The 2026.1 loader arms each parcel iframe for failure before setting its `src` (onerror, a 4-second post-load grace check, a 30-second watchdog), so a missing parcel is omitted instead of hanging the spinner.

- A composed site with a missing parcel should still load with no console errors and `preload` cleared.
- Search results from a missing parcel are silently absent; check expected-parcel coverage explicitly.
- Parcels deployed but not yet composed are invisible to the shell.

## Deploy slice contents

- **Group slice:** `<Group Dir>/` (pages, per-document CSS, search data, sitemap slice, descriptors), `<Group>.html`, `<Group>_ix.html` (when the index is generated), `<Group>_lx.js`, `<Group>_sx.js`, and `knowledge-parcel-<slug>-<hash>.zip` (`Publish/Core/Deployment/DeploymentSlice.cs`).
- **Shell slice:** everything else: entry page, `css/`, `scripts/`, `splash.html`, `search.html`, `not-found.html`, root `sitemap.xml` and `url_maps.xml`, `robots.txt`, `wwcomposition-shell.xml`.

A deploy never deletes outside its own slice; stale files from a pre-federation full deploy must be removed deliberately.
