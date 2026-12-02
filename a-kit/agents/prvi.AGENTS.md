# AGENTS.md: prvi

Puerto Rico and U.S. Virgin Islands (PRVI), 41 yearly items (1985-2025), 30 m. Pixel values: see the [catalog agent guide](../../AGENTS.md).

Projection: Albers equal-area, WGS 84 datum, center 23N, 96W; standard parallels 29.5 and 45.5 (the same as CONUS). Not EPSG:5070.

**Not yet verified.** The recipes below follow the verified CONUS recipes but have not been run against this region's published files. Run them after the first publish and remove this notice.

## Recipes

Inspect one year's file (COG, read over HTTP range requests):

```bash
rio info https://data.source.coop/rcr/usfs-tcc/v2025-6/prvi/2020/2020.tif
```

List the items and their file locations:

```python
import duckdb
c = duckdb.connect()
c.sql("INSTALL httpfs; LOAD httpfs;")
print(c.sql("select id, \"proj:shape\", assets.data.href from read_parquet('https://data.source.coop/rcr/usfs-tcc/v2025-6/prvi/items.parquet')").fetchall())
```

`assets.data.href` is relative to the item JSON, for example `./2020.tif` for the [2020 item](https://data.source.coop/rcr/usfs-tcc/v2025-6/prvi/2020/2020.json). Select `id` and `proj:shape`, not `datetime`: on Windows DuckDB's timestamp conversion needs the `tzdata` Python package.
