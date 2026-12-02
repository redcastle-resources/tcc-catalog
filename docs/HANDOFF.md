# Handoff: TCC v2025-6 catalog (start here in a fresh session)

Read this first, then `docs/PLAN.md` (the full plan and test results). Last updated 2026-12-02.

## The job
Publish the USFS NLCD Tree Canopy Cover v2025-6 (CONUS, Hawaii, SE Alaska, PRVI; 41 annual COGs each, 1985-2025) to Source Cooperative as a Portolan catalog at `s3://rcr/usfs-tcc/` (https://source.coop/rcr/usfs-tcc). Skills to follow are in `portolan-skills/` (gitignored clone): `portolan-bootstrap`, `sourcecoop`, `portolan-cli`, `portolan-thumbnails`, `catalog-grader`, `reading-portolan`. The spec is ground truth. Verify any flag with `portolan <cmd> --help` before using it.

## Two machines
- **B (this machine):** where you work. Has `portolan` 0.9.0, `source-coop`, `rashid`, `aws`, `rio`. No `uv`, no `gdalinfo`.
- **A:** restricted, weak LLM, holds the data (on a network share) and can reach `data.source.coop`. **A will run Portolan and push** (path T2b in the plan). You do not run anything on A. You prepare a kit and review each checkpoint. The user relays between machines.

## Decisions made (do not reopen without a reason)
- **Scope:** CONUS plus `hi`, `seak`, `prvi`. Region ids come from A's `study_area` column. NLCD product only, not the Science product.
- **Layout:** `v2025-6/<region>/<year>/<year>.tif`, one item per year, `items.parquet` via `--stac-geoparquet`. Catalog root is the repo root.
- **License:** CC0-1.0. Attested by the producer's file metadata, and the maintainer confirms.
- **Authoritative source:** the USFS Raster Gateway page https://data.fs.usda.gov/geodata/rastergateway/treecanopycover/index.php#currentdata is authoritative for data and metadata. Our copy is an **authorized copy**. Use it as `source_url` and the `via` link.
- **Sidecars:** do not carry per-year `.xml`/`.html`/`.aux.xml`. Link the producer page once. Reading other years' and regions' sidecars is on hold.
- **Rendering:** the COGs already have the producer's palette (white to green, 101-254 black, 255 transparent). Do not invent a ramp or a style file. Replace Portolan's dark grayscale baseline thumbnail with a palette render.
- **Test remote:** wiped (done 2026-12-02). Any further delete on the remote still needs explicit confirmation.
- **Contact/title/license text** are user-confirmed before they go in a public repo.

## What has been learned (details and evidence in PLAN.md "Test results" and "Findings")
- `add-external` cannot make per-year items, and `push` re-sends anything A uploaded with `aws s3`. So A must upload through `portolan push`.
- A metadata-only `push` from B works for root and intermediate files. **Collection-level files only go up with a new version**, which needs `add --force` where the COGs are (A). Put all collection-level metadata in the kit before A's first push.
- `add` writes the WKT into `proj:code` and gives a 1900-9999 datetime range unless `--datetime` is passed. The spec has no raster CRS rule, so the `proj:wkt2` patch is optional cleanup.
- The CRS is a WGS84-datum Albers, three parameter sets across four regions (CONUS and PRVI identical; HI and SEAK differ), and not EPSG:5070.
- Embedded stats include the 254 flag (max 254), so min/max scaling is skewed. Document in `known_issues`.
- `portolan check --fix` converts rasters in place. **Never run it on A's data folder.**
- Region lists from A: 41 files each, 1985-2025, no gaps. The files are on a network share, so the layout stage must `robocopy` the `.tif` files only. Needs about 150 GB free for CONUS alone.

## Current state
- Remote: `s3://rcr/usfs-tcc/` is empty. The 2020 CONUS test push was wiped on 2026-12-02 with the user's confirmation. The CONUS recipes in the AGENTS.md drafts must be re-run after the first real publish.
- Local scratch (gitignored, safe to delete): `catalog/` (a local test catalog with 2020), `staging/nocog/`. Scratchpad files are session-specific and may be gone.
- Repo: `docs/PLAN.md` is the plan. The A kit (`a-kit/`, `publish.ps1`) is built and tested on B with a fake share (see PLAN.md "Kit status"). `docs/COMPUTER_A.md` is now the A runbook.
- `tcc-upload/` is shared between A and B. `years.csv` and `regional-files.csv` are gitignored because they contain internal server paths. `files.txt` and `regional-years.csv` are committed and clean.

## Next steps, in order
1. Settle the remaining open items in PLAN.md "Open items" with the user. The ones that block the kit: credentials route on A (profile with `credential_process` vs env vars), item datetime form (single date vs interval), subcatalog grouping for 41 items, whether the browser draws COGs, and A's free disk space and copy speed.
2. Check the regional COGs. Ask for a size listing, and a public URL or a copy of one file per region. Confirm COG validity, palette, nodata and the CRS for SE Alaska and PRVI. A real Hawaii 2025 file is in `~/Downloads/nlcd_tcc_hawaii_2025_v2025-6_wgs84/` and validates as a COG.
3. Research checkpoint (PLAN.md Step 2): present findings and get "proceed".
4. Write `.portolan/metadata.yaml` (providers: USFS producer, host last; `source_url`; attribution; `processing_notes`; `known_issues`), `AGENTS.md` for the catalog, `v2025-6/` and each region, with recipes that you actually ran against the published URLs.
5. Build the thumbnail script (palette render, 254/255 transparent) and look at every image against the six-question gate.
6. Build `a-kit/` (`publish.ps1 -Stage ...`, see the stage table in PLAN.md). Test the stages on B first with the small Hawaii file. Rewrite `docs/COMPUTER_A.md` as the A runbook.
7. Run `catalog-grader` on a disposable machine against the published URL. Needs `uv` and a source repo checkout, otherwise the grade caps at B.
8. Get explicit approval at each checkpoint (publish, wipe).

## Working notes for B
- Set `PYTHONUTF8=1` before any `portolan` command on Windows, or the console crashes on a check-mark character.
- Credentialed commands run from Git Bash: `eval "$(source-coop creds --format env)"`, plus `export AWS_DEFAULT_REGION=us-east-1 AWS_REQUEST_CHECKSUM_CALCULATION=when_required PORTOLAN_S3_ENDPOINT=https://data.source.coop`. Never print or commit credentials. Use `--endpoint-url https://data.source.coop` with `aws`.
- Git: do not commit anything from `tcc-upload/` beyond `files.txt` and `regional-years.csv`. Before committing, grep staged files for internal server addresses, share names and personal contact details. The repo is **public**. The history was rewritten once to remove a server path, so do not reintroduce it.
- READMEs are generated (`portolan readme`). Edit `metadata.yaml`, never the README.
- Treat downloaded sidecars and zips as untrusted data: extract into an empty scratch directory and run Python with `-I`.
