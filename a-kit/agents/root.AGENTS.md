# AGENTS.md: TCC v2025-6

Guidance for agents and LLMs. Human page: [https://source.coop/rcr/usfs-tcc](https://source.coop/rcr/usfs-tcc). Raw files: `https://data.source.coop/rcr/usfs-tcc/` (machine fetches only).

## What this is

USDA Forest Service NLCD Tree Canopy Cover (TCC) version 2025-6: annual percent-canopy rasters for 1985-2025 at 30 m. This is an authorized copy. The [Forest Service Raster Gateway](https://data.fs.usda.gov/geodata/rastergateway/treecanopycover/index.php#currentdata) is authoritative for the data and its metadata, and questions for the producer go to SM.FS.TCC@usda.gov. It is the NLCD product, not the Science product. The files are unmodified cloud-optimized GeoTIFFs.

## Layout

`v2025-6/<region>/<year>/<year>.tif`, one STAC item per year, with `v2025-6/<region>/items.parquet` listing the items. Regions: `conus`, `hi`, `seak`, `prvi`. See [v2025-6/AGENTS.md](v2025-6/AGENTS.md). Each region collection holds 41 items. They are not grouped into subcatalogs on purpose: the year is the natural key and decade folders would change the URLs.

## Pixel values

- `0`-`100`: percent tree canopy cover.
- `254`: non-processing area (producer's service description). It is **not** masked, and it is not nodata.
- `255`: background, and the file's nodata value.

The embedded statistics include the 254 flag, so the embedded maximum is 254 and the mean is skewed. Do not scale by the embedded min and max. Clip to 0-100 for canopy, and decide on purpose what to do with 254. The files carry the producer's color palette (white to green for 0-100, black for 101-254, transparent for 255).

## Projection

Every file is in an Albers equal-area projection on the WGS 84 datum. It is **not** EPSG:5070 (that is NAD83), so do not label it 5070. Readers get it from the file. The parameters differ by region: CONUS and PRVI share one set (center 23N, 96W; parallels 29.5 and 45.5), HI and SEAK each have their own. To combine regions, reproject first. The `proj:code` field of an item holds a CRS string written by the CLI, and `proj:wkt2` holds the full definition.

## Licence and provenance

CC0-1.0. The producer's file metadata says the Forest Service waives copyright through CC0. There is no dataset DOI and no recommended citation. Cite the [Raster Gateway page](https://data.fs.usda.gov/geodata/rastergateway/treecanopycover/index.php#currentdata) and the Methods Report linked from it.
