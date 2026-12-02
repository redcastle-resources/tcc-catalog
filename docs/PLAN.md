# Plan: Publish NLCD Tree Canopy Cover (TCC) v2025-6 to Source Cooperative with Portolan

## Context
This repo holds docs and scripts for publishing USFS NLCD Tree Canopy Cover to [Source Cooperative](https://source.coop) as a Portolan catalog. The workflow follows the skills in [portolan-sdi/portolan-skills](https://github.com/portolan-sdi/portolan-skills) (cloned locally into `portolan-skills/`, gitignored): `portolan-bootstrap`, `sourcecoop`, `portolan-thumbnails`, `catalog-grader`, `reading-portolan`, `register-catalog`.

## Decisions so far
| Item | Value |
|---|---|
| Source service | https://imagery.geoplatform.gov/iipp/rest/services/Vegetation/USFS_EDW_NLCD_TCC_CONUS/ImageServer |
| Scope | CONUS NLCD only (41 annual rasters, 1985-2025) |
| Destination | Source Coop org `rcr`, repo `usfs-tcc` (https://source.coop/rcr/usfs-tcc); data under `v2025-6/conus/<year>/<year>.tif`. Catalog title "TCC v2025-6" |
| Remote | `s3://rcr/usfs-tcc/` via `https://data.source.coop` (catalog root = repo root; confirm, see Open items) |
| License | CC0-1.0 (user-chosen; https://creativecommons.org/publicdomain/zero/1.0/). The service itself states no license, so record this as a maintainer decision, not an attested claim |
| Maintainer | Lila Leatherman, lst.leatherman@gmail.com |
| Logo | Red Castle logo goes on the Source Coop org page only, not in the catalog |
| Catalog style | Bucket-based, via `portolan-bootstrap` (not git-backed) |
| Acquisition | Official USFS v2025-6 COGs on **machine A**; A only uploads, following `docs/COMPUTER_A.md`. All other work on **machine B** (see "Data access") |

## Findings from the ImageServer (2026-11-04)
- Mosaic dataset, 1 band, `U8`, 30 m, native service SR EPSG:3857 (WKID 102100), CONUS extent.
- Catalog items named `nlcd_tcc_conus_wgs84_v2025_6_<YYYY>0101_<YYYY>1231`, `beginyear`/`endyear` fields, 1985 onward (query the `query` endpoint for the full list).
- Pixel values: 0-100 percent canopy; 254 = non-processing area; 255 = background. (Service description.)
- Description says NLCD data are masked for non-treed features (water, non-tree crops) and smoothed to reduce interannual noise.
- Download and methods docs are linked from the service description: https://data.fs.usda.gov/geodata/rastergateway/treecanopycover/
- Not cloud-native files: the service renders images on request (`maxImageWidth` 100000, `maxDownloadImageCount` 20), so pulling 41 full-resolution CONUS years through `exportImage` is impractical and risks resampling artifacts.
- Discrepancy to resolve: part of the service's item description still says "v2023-5 ... 1985 through 2023" while the main description says v2025-6 / 1985-2025. Confirm against the Raster Gateway before writing any version claim.
- `portolan extract` supports ArcGIS feature services, WFS and Carto, not ImageServer, so acquisition needs a scripted download.
- Local tools not yet installed: `uv`, `portolan`, `source-coop`, `rashid`, `gdalinfo` (Node 24 and git are present).

## Data access (updated)
The user holds the COGs locally on machine A (restricted: no real work there) and works on machine B. The dataset is also in the GEE catalog, but not in a public GCS bucket. Options, in order of preference:
1. **Local COGs on A (primary).** User confirmed they are the official USFS v2025-6 release. Record that as a maintainer statement in `processing_notes`; still spot-check value codes (0-100, 254, 255) and CRS.
2. **USFS Raster Gateway downloads.** Check first whether they ship COGs. If so, B can fetch them directly and A is not needed. Verify file URLs, formats, sizes, CRS and use statement.
3. **GEE `Export.image.toCloudStorage(fileFormat='COG')`.** Last resort. Resampling, bands and nodata may differ from the official files, and national-scale export is slow. Record the provenance if used.
4. **ImageServer `exportImage` tiling.** Slow, limited, possible resampling. Avoid.

### Transfer paths from A (pick after sizing)
| Path | When | Notes |
|---|---|---|
| T1. A to B (drive, share or network) | Default. Portolan needs the files on B to run `scan`, `add` and `check` | B uploads afterward with `portolan push` |
| T2. A uploads straight to Source Coop with `rclone`, `s5cmd` or `aws s3` (**preferred now**: A has outbound access) | Large data, or B lacks disk or bandwidth | A runs one command only. Needs B's temporary credentials. B catalogs with `add-external` (T2a below) |
| T3. Stage in a bucket we control, then copy from a cloud VM | Very large volume or flaky links | Extra cost and moving parts |

A can make outbound connections, so T2 is now viable. The `sourcecoop` skill supports it in three ways. Items marked "verify" must be checked with `--help` before use, because the skills repo requires that for any command or flag.

**T2a. A uploads, B catalogs with `add-external`.**
1. A uploads the COGs to the repo prefix with the aws CLI or rclone, using B's temporary credentials (see below).
2. B registers them with `portolan add-external` (the `portolan-cli` skill lists it as "register remote data without copying it") pointing at the public `https://data.source.coop/rcr/usfs-tcc/v2025-6/conus/...` URLs.
3. `portolan check` reads remote assets over range requests (use `--data-scope local` or `--no-data` to skip), so B needs no local copy.
4. `portolan push` then uploads only the catalog files (STAC JSON, `items.parquet`, READMEs, `AGENTS.md`, thumbnails, styles).

Verify: that `add-external` accepts a raster, one item per year, `--item-id` and `--datetime`, and writes `data` assets that are relative or absolute as the spec needs. Also verify that the catalog stays conformant when the COGs are a "metadata-only" asset on our own host. The `portolan-bootstrap` skill treats this as a conformant mirror path when the probes show range and CORS support (PORTO-CORE-073).

**T2b. Run `portolan` on A for the push only.** If A can install `uv` and `portolan-cli`, B builds the catalog and sends the folder to A, and A runs `portolan push`. This is more work on A than T2a, so use it only if `add-external` doesn't fit.

**T2c. B pulls and syncs.** After A uploads, B can run `portolan pull` or `portolan clone` from the remote. The `portolan-cli` skill lists these. A pull conflict means someone pushed since the last pull. Use `portolan pull` first, and avoid `--force`.

Open issue: if T2a doesn't work, `portolan push` may re-upload the COGs that A already sent, because it tracks uploads through `versions.json` checksums. Test one year before the full run. Fall back to T1 or T3.

**Credentials on A (no `source-coop` install needed).** The `sourcecoop` skill gives two routes:
- On B: `eval "$(source-coop creds --format env)"` prints temporary `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY` and `AWS_SESSION_TOKEN`. Set those in A's shell, with `--endpoint-url https://data.source.coop` for aws or rclone. Do not use `PORTOLAN_PROFILE`.
- If A has the `source-coop` CLI and no browser, use `source-coop login --port 8400` with an SSH port forward (`ssh -L 8400:127.0.0.1:8400 user@A`).
- Use `aws s3 cp` or `aws s3 sync` with `--endpoint-url https://data.source.coop`. Then confirm from B with `aws s3 ls s3://rcr/usfs-tcc/ --profile source-coop --recursive`.
- Credentials expire. A 403 or `AccessDenied` means rerun the credential step. The upload tools resume.

### A-side procedure (T1 and T2)
- On A, run only: `gdalinfo` or `rio cogeo validate` output to a file (if the tools exist there), and a file name and size list. A `sha256` manifest is optional (slow on large COGs); run it after the upload if wanted.
- Never copy credentials or `rclone.conf` into git or email. Generate temporary keys on B right before the run, and delete them from A afterward. If keys expire mid-run, rerun with new keys. `rclone` skips files that already arrived.
- Test one year first. B verifies it, then A sends the rest.

The mirror-path probe (below) applies only if we fall back to the Raster Gateway.

## Steps (mapped to skill checkpoints)
1. **Setup tools.** Install `uv`, then `portolan-cli`, `source-coop` (0.3.0+), `rashid`, GDAL; install the Portolan Claude Code plugin. Verify with `--version`. Thumbnails need Node 24.12+ (present). On Windows run the push from Git Bash or WSL (POSIX `eval` credential export).
2. **Research checkpoint.** Per `portolan-bootstrap`: read portal pages, data dictionary, methods docs, producer/program, licensing terms. Tag every claim attested / cited / derived. Producer = USDA Forest Service; host = Red Castle Resources (a mirror, so `via` link, `source_url`, `updated` are required). Log undecodable values in `known_issues`.
3. **Size the data and choose a transfer path.** On A, list file names and sizes, and confirm A's outbound access. Then pick T1, T2 or T3 (see "Data access"). Validate the COGs (`rio cogeo validate` or `gdalinfo`) for tiling, overviews, compression, consistent CRS and nodata, and no `.aux.xml` or `.ovr` sidecars. Only if the Raster Gateway is the source: run the mirror-path probe, ` `portolan-skills/skills/portolan-bootstrap/scripts/probe-upstream.sh` on representative assets (Range, CORS, size); `gdalinfo /vsicurl/...` for tiling, overviews, `LAYOUT=COG`. Present size/time/cost before downloading.
4. **Layout.** One collection at `v2025-6/conus/` (exact collection path and whether Portolan accepts the nested path: see Open items) with one item directory per year (`<year>/<year>.json` + `<year>.tif`) and `items.parquet` via `--stac-geoparquet`. Keep native CRS in the COGs.
5. **Acquire + convert.** Move the COGs from A to a gitignored staging dir on B (T1), or follow T2 or T3. A scripted download applies only to the Raster Gateway fallback. Convert to COG only if validation fails; `portolan scan --suggest-collections`, `portolan check --fix --dry-run`, then `--fix`. Helper scripts live in `scripts/` and are logged in the collection `AGENTS.md`.
6. **Init + metadata.** `portolan init --title "TCC v2025-6" --auto --license CC0-1.0`; `portolan metadata init`; fill `contact`, `license`, `providers`, `source_url`, `attribution`, `processing_notes`, `known_issues`; `portolan add . --stac-geoparquet`; `portolan readme`.
7. **Docs.** Replace all `AGENTS.md` stubs with real content: CRS, value meanings (0-100, 254, 255), recipes that were actually run (GDAL/rasterio/DuckDB). Markdown-link every URL; human-facing links use `source.coop`.
8. **Styles (checkpoint).** Raster canopy ramp; check what the browser can render and note legend limits; get approval before generating anything.
9. **Thumbnails + QC.** `portolan-thumbnails`; open the catalog in the Portolan browser; verify bbox, default style, links.
10. **Validate.** `portolan metadata validate`, `portolan check`, `catalog-grader` on the local catalog.
11. **Auth + dry-run push (checkpoint).** `source-coop login`; `.env` (gitignored) with `PORTOLAN_REMOTE=s3://rcr/usfs-tcc/` and `PORTOLAN_S3_ENDPOINT=https://data.source.coop`; export creds with `eval "$(source-coop creds --format env)"`; `portolan push --dry-run`; get explicit approval.
12. **Push + verify.** `portolan push --verbose`; `rashid check --live --live-base-url https://data.source.coop/rcr/usfs-tcc/ .`; open `https://browser.portolan-sdi.org/#/external/data.source.coop/rcr/usfs-tcc/catalog.json`; re-run `catalog-grader` on the published URL; run documented queries via `reading-portolan`.
13. **Register + maintain.** Optional `register-catalog`. Add a refresh runbook (re-acquire, `portolan add . --force`, `portolan readme`, push). Upload the logo to the org page manually.

## Risks
- Credentials expire; re-run the `eval` line on 403. Do not set `PORTOLAN_PROFILE`.
- Multi-scene rasters without item directories are a known defect; lay out items before `add`.
- CONUS 30 m x 41 years is large; estimate before transferring and confirm storage and bandwidth on A and B.
- Machine A may be locked down (no outbound access, no installs). Have T1 ready as the fallback.
- Local COGs may differ from the official release (version, resampling). Compare against the service's value codes (0-100, 254, 255) and the v2025-6 label before publishing.
- Checksums: verify uploads by file size from the listing, and ask A to rerun only for bad files. Use the sha256 manifest only if A made one.
- License, title, and contact are always user-confirmed; do not state unverified claims.

## Verification
- `portolan check` and `rashid check --live` clean; `catalog-grader` grades reported at the publish checkpoint.
- Catalog loads in the Portolan browser with visible data and thumbnails.
- Every query in `AGENTS.md` runs against the published URLs.
- `aws s3 ls s3://rcr/usfs-tcc/ --profile source-coop --recursive` matches the local file list.
- Remote file names and sizes match `files.txt` from A. `rio cogeo validate` passes on the public URLs, with no download needed.

## Open items
- **Catalog root.** `PORTOLAN_REMOTE` is set to the repo root `s3://rcr/usfs-tcc/`, with data at `v2025-6/conus/<year>/<year>.tif`. B decides whether the root should be `usfs-tcc/` or `usfs-tcc/v2025-6/`, and whether Portolan accepts a nested collection path. This decides where `catalog.json` lands. Settle it before `add-external`.
- **Credentials scope.** Confirm `source-coop creds` keys can write to the `rcr` org's `usfs-tcc` repo.
