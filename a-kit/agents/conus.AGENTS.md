# AGENTS.md: conus

Conterminous United States (CONUS), 41 yearly items (1985-2025), 30 m. Pixel values: see the [catalog agent guide](../../AGENTS.md).

Projection: Albers equal-area, WGS 84 datum, center 23N, 96W; standard parallels 29.5 and 45.5. Not EPSG:5070.

Every recipe below was run against the published data on 2026-12-02 (the year 2020 item, the only one live at that date).

## Recipes

Inspect one year's file (COG, read over HTTP range requests):

```bash
rio info https://data.source.coop/rcr/usfs-tcc/v2025-6/conus/2020/2020.tif
```

List the items and their file locations:

```python
import duckdb
c = duckdb.connect()
c.sql("INSTALL httpfs; LOAD httpfs;")
print(c.sql("select id, \"proj:shape\", assets.data.href from read_parquet('https://data.source.coop/rcr/usfs-tcc/v2025-6/conus/items.parquet')").fetchall())
```

`assets.data.href` is relative to the item JSON, for example `./2020.tif` for the [2020 item](https://data.source.coop/rcr/usfs-tcc/v2025-6/conus/2020/2020.json). Select `id` and `proj:shape`, not `datetime`: on Windows DuckDB's timestamp conversion needs the `tzdata` Python package.

Read the value at a point. `rio sample` takes coordinates in the file's own CRS (metres in the Albers projection), not longitude and latitude. Great Smoky Mountains, about 35.6N 83.5W, is (1119398, 1467676) and returned `84`. Western Oregon, about 45.5N 122.0W, is (-2006854, 2777578) and returned `76`. The point (0, 1700000) in Kansas returned `0`, and a point outside the data footprint, (0, 300000), returned `255`:

```bash
echo "[1119398, 1467676]" | rio sample https://data.source.coop/rcr/usfs-tcc/v2025-6/conus/2020/2020.tif
```

To convert longitude and latitude to those coordinates, read the CRS from the file with pyproj: `Transformer.from_crs("EPSG:4326", CRS.from_wkt(<proj:wkt2 from the item>), always_xy=True)`.
