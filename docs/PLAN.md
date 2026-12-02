# Plan: Publish NLCD Tree Canopy Cover (TCC) v2025-6 to Source Cooperative with Portolan

## Context
This repo holds docs and scripts for publishing USFS NLCD Tree Canopy Cover to [Source Cooperative](https://source.coop) as a Portolan catalog. The workflow follows the skills in [portolan-sdi/portolan-skills](https://github.com/portolan-sdi/portolan-skills) (cloned locally into `portolan-skills/`, gitignored): `portolan-bootstrap`, `sourcecoop`, `portolan-thumbnails`, `catalog-grader`, `reading-portolan`, `register-catalog`.

## Decisions so far
| Item | Value |
|---|---|
| Source service | Local machine (official USFS v2025-6 COGs downloaded and stored on machine A) |
| Scope | CONUS NLCD (41 annual rasters, 1985-2025) plus three smaller regions: HI, SE Alaska, PRVI (file names, year ranges and CRS still to be confirmed, see Open items). One shared canopy rendering for every region (a `render` hint on each item, not a style file: see "Findings from the remaining skills and spec") |
| Destination | Source Coop org `rcr`, repo `usfs-tcc` (https://source.coop/rcr/usfs-tcc); data under `v2025-6/conus/<year>/<year>.tif`. Catalog title "TCC v2025-6" |
| Remote | `s3://rcr/usfs-tcc/` via `https://data.source.coop` (catalog root = repo root; confirm, see Open items) |
| License | CC0-1.0 (user-chosen; https://creativecommons.org/publicdomain/zero/1.0/). The ImageServer states no license, but the producer's file metadata (`.tif.xml`/`.tif.html`) says the USFS waives copyright through CC0 and the data can be used without permissions or fees. Record it as attested from the file sidecar, with the maintainer confirming |
| Maintainer | Lila Leatherman, lst.leatherman@gmail.com |
| Logo | Red Castle logo goes on the Source Coop org page only, not in the catalog |
| Catalog style | Bucket-based, via `portolan-bootstrap` (not git-backed) |
| Acquisition | Official USFS v2025-6 COGs on **machine A**. **A runs Portolan and pushes the catalog itself** (path T2b, see "Chosen path"). B prepares a kit and reviews each checkpoint. The kit is scripted for a weak-LLM operator on A (Windows PowerShell). Files on A are one flat folder, with the year in each file name |

## Findings from the ImageServer (2026-11-04)
- Mosaic dataset, 1 band, `U8`, 30 m, native service SR EPSG:3857 (WKID 102100), CONUS extent.
- Catalog items named `nlcd_tcc_conus_wgs84_v2025_6_<YYYY>0101_<YYYY>1231`, `beginyear`/`endyear` fields, 1985 onward (query the `query` endpoint for the full list).
- Pixel values: 0-100 percent canopy; 254 = non-processing area; 255 = background. (Service description.)
- Description says NLCD data are masked for non-treed features (water, non-tree crops) and smoothed to reduce interannual noise.
- Download and methods docs are linked from the service description: https://data.fs.usda.gov/geodata/rastergateway/treecanopycover/
- Not cloud-native files: the service renders images on request (`maxImageWidth` 100000, `maxDownloadImageCount` 20), so pulling 41 full-resolution CONUS years through `exportImage` is impractical and risks resampling artifacts.
- Discrepancy to resolve: part of the service's item description still says "v2023-5 ... 1985 through 2023" while the main description says v2025-6 / 1985-2025. Confirm against the Raster Gateway before writing any version claim.
- `portolan extract` supports ArcGIS feature services, WFS and Carto, not ImageServer, so acquisition needs a scripted download.
- Tools on B (2026-12-02): `portolan` 0.9.0, `source-coop`, `rashid`, `aws` and `rio` are installed. `uv` and `gdalinfo` are not (not needed so far).

## Data access (updated)
The user holds the COGs locally on machine A (restricted: no real work there) and works on machine B. The dataset is also in the GEE catalog, but not in a public GCS bucket. Options, in order of preference:
1. **Local COGs on A (primary).** User confirmed they are the official USFS v2025-6 release. Record that as a maintainer statement in `processing_notes`; still spot-check value codes (0-100, 254, 255) and CRS.
2. **USFS Raster Gateway downloads.** Check first whether they ship COGs. If so, B can fetch them directly and A is not needed. Verify file URLs, formats, sizes, CRS and use statement.
3. **GEE `Export.image.toCloudStorage(fileFormat='COG')`.** Last resort. Resampling, bands and nodata may differ from the official files, and national-scale export is slow. Record the provenance if used.
4. **ImageServer `exportImage` tiling.** Slow, limited, possible resampling. Avoid.

## Test results: one-year test on 2020 (2026-12-02)
Run on B against the live remote. Skills used: `portolan-cli`, `sourcecoop`, `portolan-bootstrap` (read in full), plus `portolan <cmd> --help` for flags.

**The 2020 COG (uploaded by A, read over public HTTPS)**
- Valid COG (`rio cogeo validate`). 512x512 tiles, deflate, overviews 2 to 512, `uint8`, 1 band, 154,180 x 97,279 px, 30 m, 3,652,875,982 bytes.
- Range requests work (HTTP 206) and CORS is open (`Access-Control-Allow-Origin: *`), so the probes for PORTO-CORE-043 and -045 pass.
- Nodata is 255. Values seen in the coarsest overview: 0-99, 254, 255. Matches the service's codes. **254 (non-processing area) is not masked as nodata**, so say so in `known_issues` and `AGENTS.md`.
- CRS is a WGS84-datum Albers Conic Equal Area (parallels 29.5/45.5, center 23N/96W). GDAL does **not** match it to EPSG:5070 (NAD83), so do not label it 5070.
- No processing is needed on A. The files are already COGs.

**Credentials**
- Cached `source-coop` credentials (`eval "$(source-coop creds --format env)"`) can list, write and delete under `s3://rcr/usfs-tcc/`. Closes the old "Credentials scope" item.
- The `aws` profile `source-coop` does not exist on B. Use the env-var route, or set up the profile (see "Credentials on A").

**Portolan behavior**
| Finding | Consequence |
|---|---|
| `add-external` registers one collection with one `data` asset. It cannot make one item per year | T2a (A uploads, B catalogs with `add-external`) is **ruled out** |
| `add` needs the file on disk (checksums, band stats, bbox) | The machine that runs `add` must hold the COGs |
| `push` decides what to upload from the sha256 values in the remote `versions.json`. Files A put there with `aws s3` have no record | A's direct S3 upload is sent again by `push` (confirmed: 3.4 GB re-uploaded). So A must upload through `push`, not `aws s3` |
| `push` first copies the existing remote object to `.portolan/push-backup/<id>/...` | The re-upload left a 3.4 GB backup copy in the repo. Expect one per overwritten file and clean up (delete needs approval) |
| Nested layout `v2025-6/conus/<year>/<year>.tif` is accepted. Portolan writes an intermediate `v2025-6/catalog.json` | Catalog root = repo root. Settles that open item |
| `PTL-COL-001` (single file wrapped as an item) fires with one year | Expected. Per `portolan-bootstrap` (PORTO-CORE-071), it goes away once there are several years |
| Without `--datetime`, items get `datetime: null` and a 1900 to 9999 range | Pass `--datetime <year>-01-01` per year (one `add` per year), or set `defaults.temporal` |
| `add` writes the WKT into `proj:code` | Patch each item: `proj:code` to `null`, WKT to `proj:wkt2` (**per the STAC projection extension, not yet checked against the Portolan spec**). Look for a supported way first |
| Metadata-only push from B (no COGs on B): root and intermediate files (`README.md`, `catalog.json`, `versions.json`, `AGENTS.md`) go up. `portolan status` shows the COG as "missing from disk", which is a warning, not a blocker | B can maintain the catalog and intermediate levels |
| Collection-level files (`collection.json`, collection `README.md`, item JSON, `items.parquet`, thumbnails) are **not** pushed unless a new version is created ("0 version(s)") | Per `portolan-bootstrap`, a later edit to `metadata.yaml` needs `portolan add . --force` and then `portolan readme`. `--force` re-reads the COGs, so it must run where they are (A) |
| READMEs are generated. A hand edit does not survive and is not pushed | Edit `.portolan/metadata.yaml` and run `portolan readme` |
| Windows console crashes on a check-mark character | Set `PYTHONUTF8=1` (and `PYTHONIOENCODING=utf-8`) before any `portolan` command |

## Findings from the remaining skills and spec (2026-12-02)
Read: `portolan-thumbnails`, `catalog-grader` (and `reference/rubric.md`), `reading-portolan`, and from `portolan-spec` (fetched from `main`, while the skills pin **v0.3.0**, so re-check any rule that matters against the tag): `core.md`, `formats.md`, `styling.md`, `incubating/geotiff-stats-headers.md`, `incubating/raster-styling.md`.

**Our COGs meet the raster requirements** (`formats.md` "Raster", "Optimized GeoTIFF conformance", "Raster statistics")
- Square 512x512 tiles. Overviews halve each step down to 512x (coarsest level is 301x190 px, under one tile). Georeferencing is on the full-resolution IFD.
- Embedded `STATISTICS_MINIMUM/MAXIMUM/MEAN/STDDEV` and `STATISTICS_VALID_PERCENT` (required with a nodata value) are in the `GDAL_METADATA` tag about 2 KB into the file, so inside the leading header block.
- No `STATISTICS_APPROXIMATE` tag, so the stats present themselves as exact. Check this claim on the regional files too.
- **Stats include the 254 flag.** Nodata is 255 only, so the embedded max is 254 and the mean (21.29) is skewed by 254-valued pixels. Anything that scales by min/max (the render extension) will stretch 0-254 instead of 0-100. We do not modify the official files, so record this in `known_issues` and set the display range explicitly (see Step 7).

**Raster collections and layout** (`core.md` "Raster Collections")
- A multi-scene collection MUST use one item per scene with the COG at item level, and scene COGs MUST NOT be collection-level assets. Our layout is correct. A single-COG collection is the exception, which explains `PTL-COL-001` in the one-year test.
- A collection with 20 or more children SHOULD organize them into subcatalogs (PORTO-CORE-078). CONUS has 41 yearly items. The spec mentions grouping a raster collection's items by year, and `portolan-bootstrap` says to group by year or the publisher's topics, never an invented taxonomy. Decide whether to leave it flat (simplest, and `items.parquet` makes year lookup trivial) or group (see Open items).

**Visualization: the vector tooling does not apply** (`core.md` "Visualization", `incubating/raster-styling.md`)
- A display-ready COG takes the "render from source" path and **needs no separate style file**. MapLibre style files and PMTiles are for vector data. Raster styling (continuous colormaps, legends) is still an open spec issue (#41).
- So the "one shared canopy style" decision becomes: one shared rendering hint on every item (the STAC `render` extension: display range 0-100 and a canopy colormap), not a `style` asset. Whether the Portolan browser draws a COG at all is not covered by the skills, and `reading-portolan` says browser raster rendering is out of scope. Test it in the browser at QC.
- Every geospatial collection MUST still have a **thumbnail generated from default styling**. `portolan add` made a baseline item thumbnail, but `PTL-VIZ-001` wants one on the collection. The `portolan-thumbnails` skill (chiitiler over PMTiles with a style asset) does not apply to rasters, so we draw our own from a COG overview with the canopy ramp. We must still pass its six-question visual gate (Gate 2) and view each image. `portolan add` leaves a registered thumbnail alone, and a file named `thumbnail.<ext>` or `preview.<ext>` is treated as user-chosen. After replacing a thumbnail, run `portolan check --fix` so `file:size` and `file:checksum` match (PORTO-CORE-030).
- I have not yet looked at the baseline `2020.thumb.jpg` Portolan generated. Look at it before deciding how much to replace.

**Classification and legend** (`formats.md` "Classified rasters")
- TCC is a continuous raster (0-100) with two flag values (254, 255). Continuous rasters SHOULD NOT carry `classification:classes`, and the spec says a color table alone does not make a raster classified. Describe the flags in `AGENTS.md` and `known_issues`, and do not add a classes list unless we decide the flags justify one (open item).

**Temporal and CRS**
- `datetime` is a SHOULD (`core.md` "Temporal Metadata"). Each item is a calendar year, so an interval (`start_datetime` 01-01, `end_datetime` 12-31) represents it better than a single `datetime` of 01-01. `add --datetime` takes one date. Test whether it accepts an interval, or patch the item JSON.
- The spec has **no CRS or `proj:` requirement for rasters**. The `proj:code` field holding WKT is a CLI defect, not a spec question. My patch (WKT into `proj:wkt2`, `proj:code` null) is optional cleanup, so keep it small and consider filing an issue upstream (`portolan-bootstrap`: "fix upstream faults upstream").

**Grading** (`catalog-grader`)
- `collect_facts.py` needs `uv` (not installed on B) and a published root URL. It **runs SQL and Python from the catalog's own docs**, so run it on a disposable machine, not on A or B's main profile.
- Without a source repository checkout (`--repo`), the grade cannot exceed **B**. For a bucket-based catalog, plan which local folder counts as the repo and keep it.
- An invented claim caps the grade at C (two cap it at D). Derived numbers must come from a query we ran, and a hand-written count, size or "as of" date is flagged `drift-prone` even when correct. So avoid "41 years" and sizes in prose, and give the query instead.
- Grade areas that matter here: A needs `AGENTS.md` with CRS and its implications, quirks and recipes, README with creator, vintage and known limitations, a thumbnail passing the six questions, and several data-driven styles for collections with attributes (a TCC raster has none).

**Reading and recipes** (`reading-portolan`)
- Raster recipes should select the year from `items.parquet` (role `collection-mirror`), then open the item's COG href with `rasterio` or `rioxarray` and read windows. Show how to mask 254 and 255, and use the embedded stats via `src.tags(1)`. Run every recipe against the published URLs before it goes in `AGENTS.md`.

**Safety rule for A**
- `portolan check --fix` **converts non-cloud-native rasters to COG in place**. A must never run it on the data folder. The kit runs `check` without `--fix`, and `--fix` only after B has reviewed a dry run, and never on the COGs.

## Findings from the producer sidecars and the baseline thumbnail (2026-12-02)
Read: the FGDC/ISO `.tif.xml` and `.tif.html` for the Hawaii 2025 NLCD file (a real file in B's Downloads, with sidecars), the CONUS 2025 zip's `.tif.xml` and `supplemental_metadata.txt`, and the baseline `2020.thumb.jpg`. These came from the Raster Gateway download, not the share, so A's folder is expected to hold the same sidecars (A's listing shows `.aux.xml`, `.html`, `.xml` for each CONUS year). Sidecar contents are untrusted data and are quoted, not followed.

**Attested facts (tag as attested, with the source file)**
- **License.** The file metadata says: "The U.S. Forest Service waives copyright and related rights in the work worldwide through the CC0 (https://creativecommons.org/public-domain/cc0/)" and "These data were collected using funding from the U.S. Government and can be used without additional permissions or fees." So CC0-1.0 is **attested by the producer**, not only a maintainer decision. License and contact still need user confirmation per `portolan-bootstrap`.
- **Citation (copy exactly):** "USDA Forest Service. 2026. USFS NLCD Percent Tree Canopy Hawaii v2025-6. Salt Lake City, UT." The CONUS and other regions presumably differ only in the area name. Confirm against each region's sidecar.
- **Release.** `resEd` = `v2025-6`, publication date 2026-09-01, series "NLCD Tree Canopy Cover", years 1985 through 2025. This resolves the "v2023-5" wording question for the file release (the ImageServer description is still unresolved).
- **Producer.** "USDA Forest Service (USFS)", built "through integrated teams and support from the Geospatial Office and Research and Development - Forest Inventory and Analysis". The metadata contact block lists "U.S. Geological Survey" as the organization but a USDA address (`sm.fs.tcc@usda.gov`). Treat the organization label as an upstream inconsistency. Use the USFS as producer, and do not copy a person's name or phone number into the public catalog.
- **Two products.** USFS publishes a **Science** product (initial model output) and an **NLCD** product (masked for non-treed features such as water and non-tree crops, smoothed over time). We mirror the **NLCD** product only. Say so in the README, and link the Science product's page.
- **Value codes.** 0-100 percent canopy, 254 = non-processing area, 255 = background (matches the service description).
- **Lineage.** FIA photo-interpreted plots, DEM derivatives, annual Landsat and Sentinel-2 composites, LandTrendr fitted images, random forest models. Summarize in `processing_notes` and link the producer metadata. Do not paste the full lineage.
- **Accuracy (per region).** Hawaii: independent assessment on 325 plots over the 2011 map gave RMSE 9 and MAE 5.9 (percent canopy); model RMSE 22.1, PVE 71.9. Each region has its own numbers. Put them in each region's `AGENTS.md` and cite the sidecar. Do not copy Hawaii's numbers to another region.
- **Appropriate use.** Regional to national assessments, total extent, aggregated summaries. Not for legal boundaries or title. Include this limitation in the README.

**CRS differs by region (CONUS and PRVI share one).** CONUS uses Albers Conic Equal Area with center 23N/96W and parallels 29.5/45.5. Hawaii's file uses center 3N/157W and parallels 8/18, same WGS84 datum and 30 m cells. Measured: SE Alaska has its own parameters (50N/154W, parallels 55/65). PRVI is identical to CONUS (23N/96W, 29.5/45.5). Record the CRS per collection, and never describe them as one CRS. This is also an implication for consumers: do not mosaic regions without reprojecting.

**The COGs carry an embedded color table (display-ready).**
- Both the Hawaii file and the CONUS 2020 file on Source Coop have a palette: 0 is white, then a smooth ramp to dark green at 100, then 101 to 254 opaque black, and 255 transparent.
- Per `formats.md`, an embedded color table is authoritative for rendering, and a display-ready COG needs no style file. **So we do not invent a canopy ramp.** The "render hint" plan in the earlier findings is replaced: use the embedded palette.
- `portolan add`'s baseline thumbnail ignored the palette. It is a 512x323 grayscale image of the raw values (mean brightness about 13 of 255, 70% of pixels near black), so it fails the visual gate (legibility). Replace it with a render that applies the embedded palette, with 254 and 255 drawn transparent or white so the non-processing area does not read as black land. Consider filing this upstream.
- The embedded stats still include the 254 flag (max 254), which skews anything scaling by min/max. The palette avoids that for display. Keep the note in `known_issues`.
- The asset has `render:colormap_name: viridis` from Portolan. That does not match the file's palette, so check whether a viewer would use it instead of the embedded table, and remove or correct it if so.

**Authoritative source and sidecars (decided 2026-12-02)**
- The authoritative source for the data **and its metadata** is the USFS Raster Gateway: [NLCD Tree Canopy Cover, current data](https://data.fs.usda.gov/geodata/rastergateway/treecanopycover/index.php#currentdata). The Source Cooperative copy is an **authorized copy** of that authoritative version. Use this URL as `source_url` and the `via` link, say "authorized copy" in the README provenance and `processing_notes`, and point readers there for the producer's metadata, methods and any newer release.
- **Do not carry the per-year sidecars** (`.xml`, `.html`, `.aux.xml`). Link the producer's page once instead. Do not rehost or summarize their long text (lineage, disclaimers, civil-rights notice). Quote only the short attested items we rely on (license, citation, product definition, value codes, per-region accuracy) and cite the producer page.
- `supplemental_metadata.txt` (CONUS random forest metrics) is not carried either. It stays at the producer's page.
- **On hold:** reading the sidecars for the other years and regions. The Hawaii and CONUS 2025 sidecars were enough to settle license, citation and product definition. Re-open only if a regional release differs.

## Chosen path: A runs Portolan (T2b)
A holds the files, so A runs `init`, `add` and `push`. Nothing is moved twice. B prepares everything that needs judgment and reviews each checkpoint.

Alternatives considered:
| Path | Verdict |
|---|---|
| T1. A sends COGs to B, B pushes | Works. One transfer A to B, one upload from B. Fallback if A cannot run Portolan |
| T2a. A uploads with `aws s3`, B catalogs | Ruled out: `add-external` has no per-year items, and `push` re-sends the files anyway |
| A uploads, B downloads about 140 GB and pushes | Works, but moves each file three times |
| Hand-write `versions.json` and items so `push` skips A's uploads | Not recommended. Depends on undocumented internals and bypasses `check` |
| T3. Stage in a bucket we control | Not needed |

**Prerequisites on A:** Python and `uv`, then `uv tool install "portolan-cli[aws]"` (the `aws` extra lets Portolan refresh credentials during a transfer), the `source-coop` CLI (0.3.0 or later), and outbound access to `data.source.coop`. Set `PYTHONUTF8=1`.

**Credentials on A** (pick one; decide before handoff)
- *Profile route (preferred for a multi-hour push).* `~/.aws/config` has `[profile source-coop]` with `credential_process = source-coop creds` and `endpoint_url = https://data.source.coop`. Run `source-coop login` once on A (browser, or `source-coop login --port 8400` with an SSH port forward), then `portolan push --profile source-coop`. Credentials refresh during long transfers. (`sourcecoop` skill, "The AWS profile".)
- *Env-var route.* B generates `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY` and `AWS_SESSION_TOKEN` just before the run and sends them over a private channel (never email or git). Keys expire, and a 403 or `AccessDenied` means rerun with new keys. Push resumes. Keys exist only in A's terminal window.
- Never copy credentials or `rclone.conf` into git. Use a `.env` (gitignored) with `PORTOLAN_REMOTE=s3://rcr/usfs-tcc/` and `PORTOLAN_S3_ENDPOINT=https://data.source.coop` (the CLI refuses these keys in `config.yaml`).

### The kit B builds for A (`a-kit/`)
Everything is scripted for a weak-LLM operator on A (Windows PowerShell). A makes no decisions, never edits JSON, and never runs `portolan` by hand.
- `publish.ps1 -Stage <name>`. Each stage prints exactly `PASS <stage>` or `FAIL <stage>: <reason>` plus one line to paste back to B. Every stage is safe to rerun.
- Prefilled `.portolan/metadata.yaml` (contact, license CC0-1.0, providers, `source_url`, attribution, `processing_notes`, `known_issues`) and `config.yaml`, in place **before** the first `add` (otherwise `add --force` is needed to apply them).
- Real `AGENTS.md` content for the catalog, `v2025-6/` and each region collection (stubs are never overwritten by the CLI, and an unedited stub is a published defect).
- The shared canopy style (one ramp for all regions) and the thumbnail approach (see `portolan-thumbnails`). Decide whether these need the full COGs, and if so run them on A.
- A fixer script for the per-item `proj:wkt2` patch and a year-table checker.

| Stage | Runs on | What it does | Checkpoint (B approves) |
|---|---|---|---|
| `check-tools` | A | `portolan --version` (0.9.0), `source-coop --version` (0.3.0+), outbound access, creds | Pasted output |
| `layout` | A | Build `catalog\v2025-6\<region>\<year>\<year>.tif` from the network share (`robocopy` of the `.tif` files only, since a hardlink cannot cross a share; check A's free disk first, about 150 GB for CONUS alone). Parse the year from the file name. Stop on a missing, duplicate or unparseable year, or an extra file. Print the year table | B reviews the year table |
| `add-one` | A | `init`, then `add` for 2020 with `--datetime 2020-01-01`, run the fixer, `check` | B reviews |
| `push-one` | A | `push --dry-run`, then real `push` for 2020 | B verifies the public URL, `rashid check --live`, `check --live` |
| `add-all` | A | One `add` per remaining year with that year's datetime, `--stac-geoparquet`, then the fixer, `readme`, `check` | B spot-checks several years |
| `push-all` | A | `push --dry-run`, then `push --verbose` (resumable). Rerun after any 403 | B verifies sizes and COG validity over public URLs |
| `regions` | A | Same stages for each of HI, SE Alaska and PRVI | B checks each region's CRS, years, values |

**Kit status (2026-12-02).** Built in `a-kit/`: `publish.ps1` (stages `check-tools`, `layout`, `add-one`, `add-all`, `check`, `push-dry`, `push`), `tools/patch_catalog.py`, `tools/make_thumbnail.py`, `metadata/`, `agents/`, `local.ps1.example`. `docs/COMPUTER_A.md` is rewritten as the A runbook. Tested on B against a fake share built from the real Hawaii 2025 file (5 fake years): every stage passes, `portolan check` conforms, `push-dry` works. **Not tested:** a real `push`, A's environment (`uv tool dir`, credential profile, UNC share, `robocopy` over the network), and CONUS-sized files. Findings from the tests:
- `portolan rm -f` on an item thumbnail **deletes the whole item folder** (tif and json). The kit uses `portolan rm --keep` (untrack only) and the patcher deletes the file.
- `add` on a year folder sets the collection thumbnail to that item's baseline thumbnail. The patcher then rewrites the collection `thumbnail` asset to `./thumbnail.png` with size and checksum (same multihash format as Portolan).
- Item JSON and `collection.json` are not tracked assets in `versions.json`, so patching them after `add` is safe as long as a version is pushed afterwards. `portolan stac-geoparquet -c v2025-6/<region>` regenerates `items.parquet` from the patched items.
- Nested `.portolan/metadata.yaml` files placed before the first `add` are picked up (3 files validated, collection README and providers correct).
- `add-one` leaves `PTL-COL-001` and `PTL-VIZ-001` (single year, no collection thumbnail yet), which the kit allows. `add-all` must come back clean.

Metadata changes after the first push:
- Root and intermediate files: B edits and pushes (tested).
- Collection-level files: the kit gets a `push-meta` stage. B sends the edited `metadata.yaml` and docs, A runs `add . --force`, `readme`, then `push`. COGs whose hashes match are skipped. Front-load all collection-level metadata into the kit to make this rare.

## Steps (mapped to skill checkpoints)
Step numbers follow `portolan-bootstrap`, `sourcecoop` and the checkpoint table. Items marked B run on B, A in the kit.

1. **Setup (B, done).** `portolan` 0.9.0, `source-coop`, `rashid`, `aws`, `rio` are installed. Set `PYTHONUTF8=1`. On Windows, run credentialed commands from Git Bash (POSIX `eval`).
2. **Research checkpoint (B).** Per `portolan-bootstrap`: read the portal pages, data dictionary, methods docs, producer and licensing terms (Raster Gateway: https://data.fs.usda.gov/geodata/rastergateway/treecanopycover/). Tag every claim attested, cited or derived, and put the source URL in `processing_notes`. Confirm the v2025-6 versus v2023-5 wording. Producer = USDA Forest Service. The USFS Raster Gateway is the authoritative source for data and metadata, and our copy is an authorized copy. Host = Red Castle Resources, so this is a **mirror**: `via` link, `source_url` and `updated` are required (PORTO-CORE-053, -057). **License, title and contact are always user-confirmed** (see Open items). Present the findings and ask "proceed with this set?" before building the kit.
3. **Mirror-path assessment (B, done for the COGs we host).** Probes on the uploaded 2020 file pass (see Test results). We host full copies, so no upstream probe is needed. `probe-upstream.sh` only applies if the Raster Gateway becomes the source.
4. **Layout (kit).** One collection per region at `v2025-6/<region>/` with one item directory per year (`<year>/<year>.json` + `<year>.tif`) and `items.parquet` via `--stac-geoparquet` (PORTO-CORE-071, PORTO-FMT-040 to -042). Region ids to confirm. Keep native CRS in the COGs.
5. **Metadata (B, before `add`).** `portolan metadata init`, then fill `contact`, `license`, `providers` (producer first, then host last), `source_url`, `attribution`, `processing_notes`, `known_issues`. Validate with `portolan metadata validate`. Do this before `add` so it applies. Later edits need `add . --force` then `portolan readme`.
6. **Docs (B).** Replace every `AGENTS.md` stub: CRS (WGS84 Albers, not EPSG:5070) and what it costs a consumer, value meanings (0-100, 254, 255, nodata = 255, 254 is not masked), and recipes that were actually run (GDAL, rasterio, DuckDB). Every URL is a markdown link, and human-facing links use `source.coop`. Every query must be run against the published data (`reading-portolan`).
7. **Rendering plan (checkpoint, B).** Rasters take the "render from source" path, so there is no MapLibre `style` asset. The COGs already carry the producer's palette (white to green, 0-100; 101-254 black; 255 transparent), which `formats.md` treats as authoritative, so the shared rendering for all regions is **the embedded palette, with no new ramp**. Verify every regional file has the same palette. Check what the Portolan browser actually draws for a COG (and whether it reads the palette or the `render:colormap_name: viridis` hint Portolan writes), and note legend limits. Present and get approval before generating anything.
8. **Thumbnails and QC (B).** The `portolan-thumbnails` tooling is vector-only, and Portolan's baseline thumbnail is a dark grayscale that fails the legibility gate. Generate each collection thumbnail from a COG overview using the embedded palette (254 and 255 shown as transparent or white), script in `scripts/`, logged in `AGENTS.md`. Look at every image and pass the six-question Gate 2 (data present, data is the subject, 3:2 landscape, complete, legible at about 350x230, distinct from siblings). Run `portolan check --fix` only on the catalog (never the data) so `file:size` and `file:checksum` match. Open each collection in the data browser. Check the bbox is tight and every link resolves.
9. **Validate (B, then A).** `portolan metadata validate`, `portolan check`, and `catalog-grader` on the local catalog. Expect the single-year `PTL-COL-001` to be gone once there are several years.
10. **Quality-control checkpoint, then publish checkpoint (B approves).** Present file count, total size, destination, grades and accumulated warnings. Ask before pushing, as `portolan-bootstrap` and `sourcecoop` require.
11. **Push (A, kit stages `push-one` then `push-all`).** `portolan push --dry-run`, approval, then `portolan push --verbose`. The 2020 test comes first.
12. **Verify (B).** `rashid check --live --live-base-url https://data.source.coop/rcr/usfs-tcc/ .` (standalone rashid 0.4.0) and `portolan check --live --url https://data.source.coop/rcr/usfs-tcc/`. Open https://browser.portolan-sdi.org/#/external/data.source.coop/rcr/usfs-tcc/catalog.json. Run `catalog-grader` on the published URL. Run the documented queries with `reading-portolan`. Confirm `aws s3 ls s3://rcr/usfs-tcc/ --recursive` matches A's file list (sizes and names). `rio cogeo validate` should pass on public URLs, with no download.
13. **Register and maintain.** Optional `register-catalog`. Add a refresh runbook: re-acquire, `portolan add . --force`, `portolan readme`, push. Upload the logo to the org page manually.

## Test remote: clean up before handoff
**Done 2026-12-02:** all 16 test objects (7.31 GB, including the push-backup copy) were deleted with the user's explicit confirmation. `s3://rcr/usfs-tcc/` is empty. The CONUS recipes in `a-kit/agents/conus.AGENTS.md` ran against that test file, so re-run them after the first real publish.

Before A's first push, wipe the test content in `s3://rcr/usfs-tcc/` so A starts clean (decision made 2026-12-02). That includes the test catalog files (the root README currently shows a placeholder maintainer), `v2025-6/`, and `.portolan/push-backup/`. Deleting needs explicit confirmation at that time. B's local `catalog/` and `staging/nocog/` are gitignored scratch.

## Risks
- Credentials expire. Profile route or rerun the `eval`. A 403 or `AccessDenied` means rerun. Push resumes.
- Multi-scene rasters without item directories are a known defect. Lay out items before `add`.
- CONUS 30 m x 41 years is about 140 GB, plus regions. Confirm A's disk, bandwidth, and that a push of about 3.4 GB per file finishes (observed about 20 MiB/s from B).
- A is restricted and has a weak LLM. If A cannot install Portolan or reach `data.source.coop`, fall back to T1.
- Collection-level metadata changes need the COGs (A). Front-load metadata to avoid this.
- Local COGs may differ from the official release. Provenance is a maintainer statement. Still compare against the service's value codes and the v2025-6 label before writing version claims.
- `push` copies each overwritten remote object to `.portolan/push-backup/`. Watch for storage growth and clean up with approval.
- The `proj:wkt2` patch is unverified against the Portolan spec. If the spec or CLI has a supported route for a non-EPSG CRS, use that.
- Skills drift: skills pin portolan-cli 0.9.0 (`portolan-skills/pins.toml`). Re-verify any flag with `--help` before relying on it.
- License, title and contact are always user-confirmed. Do not state unverified claims.

## Verification
- `portolan check` (local), then `portolan check --live` and `rashid check --live` on the published URL, clean.
- `catalog-grader` grades reported at the publish checkpoint and again on the published URL.
- Catalog loads in the Portolan browser with visible data and thumbnails.
- Every query in `AGENTS.md` runs against the published URLs.
- `aws s3 ls s3://rcr/usfs-tcc/ --recursive` matches A's file listing (names and sizes).
- `rio cogeo validate` passes on the public URLs, with no download.
- Each collection has one item per year and `items.parquet` has one row per item.

## Open items
- **Regions (mostly settled 2026-12-02, from A's `regional-files.csv` and `regional-years.csv`).** Each of HI, SE Alaska and PRVI has 41 files for 1985-2025, with no gaps or duplicates, and the year list matches the file names. Source folders on the network share: `HAWAII`, `SEAK`, `PRUSVI` (next to `CONUS`), each under `nlcd_tcc\albers_wgs84\`. File names follow `nlcd_tcc_<area>_wgs84_v2025-6_<YYYY>0101_<YYYY>1231.tif` (`hawaii`, `seak`, `prusvi`, and `conus`). Region ids for the catalog, taken from A's `study_area` column: `conus`, `hi`, `seak`, `prvi`. **Still to confirm:** file sizes per region (A sent a size listing for CONUS only), that each regional file is a valid COG with embedded stats and the same Albers WGS84 CRS parameters (the folder name suggests so but nothing has read the files), and whether the regional nodata and flag values match CONUS.
- **Files are on a network share, not on A's disk.** Every path is a UNC path on an internal file server (address and share name deliberately not recorded here). A hardlink cannot cross a network share, so the `layout` stage must copy (`robocopy`) onto A's local disk, or Portolan must run against a local copy. CONUS alone is about 149 GB of `.tif` (largest about 3.7 GB), plus the three regions. Check A's free disk space, and the copy speed over the network, before choosing. Another option is to run the kit on a machine with the share mounted and fast disk.
- **Sidecar files.** The CONUS folder holds `.tif.aux.xml`, `.tif.html` and `.xml` next to each `.tif`. Upload and catalog only the `.tif`. The `.html` and `.xml` look like producer metadata. They could be linked as `metadata` role assets (`portolan-bootstrap`), so have B look at one before deciding. The kit must copy only `*.tif` and leave out the sidecars (no `.aux.xml`, which would break the embedded-stats rule if it were read instead of the tags).
- **Do not commit `tcc-upload/`.** The CSVs contain an internal server address and share path. The folder is not in `.gitignore`.
- **Credentials route on A.** Profile with `credential_process`, or env vars. Does A have a browser for `source-coop login`, or does it need an SSH port forward?
- **`proj` handling (narrowed).** The spec has no raster CRS or `proj:` rule, so this is cosmetic. Decide whether to patch (`proj:wkt2`) or leave the CLI's `proj:code` WKT, and whether to file an upstream issue.
- **Thumbnails (decided 2026-12-02, tested on B with the HI 2025 file).** One palette thumbnail per region collection, no item thumbnails. `a-kit/make_thumbnail.py SRC thumbnail.png` renders the latest year (2025) from the file's own palette (0-100 palette, 254/255/other background, 3:2 canvas, full extent letterboxed). Placing `thumbnail.png` in the collection folder before `portolan add` registers it as the collection's `thumbnail` asset (the CLI keeps a supplied thumbnail.png; `--no-thumbnails` and `thumbnails.enabled=false` both **skip registering it**, so leave thumbnails on). `add` always writes a dark grayscale baseline `<year>.thumb.jpg` per item whatever the flags. The kit must delete each item's baseline thumbnail file and its `thumbnail` asset after `add`; `portolan check` raised no extra finding after that, and an unchanged re-`add` does not bring them back, but any `--force` re-add does. Wide regions (SEAK and PRVI, about 2.5:1) stay full extent and letterboxed. Still to do: run the same on the real files on A, and confirm the browser draws the collection thumbnail.
- **`add --datetime` (tested 2026-12-02).** It takes a single date or datetime only. An interval such as `2025-01-01/2025-12-31` is rejected. So the kit passes `--datetime YYYY-01-01` per year (one `add` per year folder) and patches `start_datetime`/`end_datetime` to the calendar year afterwards.
- **Render hints.** The COGs have an embedded palette. Confirm the Portolan browser draws COGs at all, which source it uses (palette vs the `render:colormap_name: viridis` Portolan writes), and remove or correct the hint if it misleads.
- **Sidecars (decided).** Link the producer's page once, no per-year sidecar assets. Still unread and on hold: the sidecars for other years and regions.
- **Contact in the file metadata.** The sidecar lists the USGS as the contact organization with a USDA mailbox. Do not copy personal contact details. Decide the upstream contact line, if any.
- **Item datetime.** Test `add --datetime` with an interval, else patch `start_datetime`/`end_datetime` to the calendar year and leave `datetime` null.
- **Subcatalog grouping (decided 2026-12-02).** Flat. Each region is one collection holding its 41 yearly items (PORTO-CORE-078 is a SHOULD, applies to the 41 children of each region, and decade subcatalogs would change the `<region>/<year>/<year>.tif` URLs). Record the exception in `metadata.yaml` and the collection `AGENTS.md`.
- **Decided 2026-12-02:** credentials on A via a `credential_process` profile (preflight checks `source-coop login` access); item datetime is a calendar-year interval (test `add --datetime`, else patch); A's disk space and copy speed come from a preflight stage in the kit.
- **Regional CRS from A (2026-12-02, `tcc-upload/regions-crs.csv`, gitignored).** Read on A from its own 1985 files (HI, SEAK, PRVI). They carry exactly the same WKT parameters as the 2025 files I checked from the gateway, so the CRS is stable across years within each region. The file has no CONUS row, so ask A for one if we want it confirmed from A's side.
- **Regional COG check (2026-12-02, 2025 file per region, downloaded from the producer's gateway).** `rio cogeo validate` passes for HI, SEAK and PRVI. All: uint8, nodata 255, 512x512 tiles, deflate, embedded palette, 30 m, embedded STATISTICS_* tags at offset ~2.2 KB with no STATISTICS_APPROXIMATE, max 254 (same flag skew as CONUS). Four regions, three WGS84-datum Albers parameter sets (CONUS and PRVI are identical, corrected 2026-12-02): HI center lat 3/lon -157, parallels 8/18; SEAK 50/-154, parallels 55/65; PRVI 23/-96, parallels 29.5/45.5. No region is EPSG:5070. 2025 zip sizes: CONUS 3.6 GB, HI 10.6 MB, PRVI 9.1 MB, SEAK 101.6 MB. The producer page offers per-year zips for v2025-6 at `docs/v2025-6/nlcd_tcc_<conus|hawaii|prusvi|seak>_<YYYY>_v2025-6_wgs84.zip`, and also lists older v2023-5 HI and PRUSVI zips.
- **Flag values.** Decide whether the 254 and 255 flags justify a `classification:classes` list on a continuous raster (the spec says continuous rasters SHOULD NOT carry one), and whether to record the skewed embedded stats only in `known_issues`.
- **Pinned spec version.** Skills describe spec v0.3.0 and portolan-cli 0.9.0. I read the spec's `main`. Re-check rules we depend on against the v0.3.0 tag.
- **Catalog-grader inputs.** Where does the "source repo" checkout live for a bucket-based catalog, and which disposable machine runs `collect_facts.py`? `uv` is not installed on B.
- **Skills still unread.** `register-catalog`, `automated-catalog-updates` and `report-catalog-issue` (only needed at the end or for upstream issues). `portolan-spec` `best-practices/documentation.md` was downloaded but not read in full.
- **Maintainer contact.** Contact name and email, and the host `url` or `email` (PORTO-CORE-051), are user-confirmed before they go into a public repo.
- **Version claims.** Provenance of A's files (official USFS v2025-6 versus self-generated) is a maintainer statement. Resolve the v2023-5 wording discrepancy first.
- **`docs/COMPUTER_A.md`** still describes the old aws-upload runbook for CONUS only. It is superseded by the kit and needs rewriting once the plan is agreed.
