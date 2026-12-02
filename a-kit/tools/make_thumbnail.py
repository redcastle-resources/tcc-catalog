"""Render a palette thumbnail of one TCC COG (local path or https URL).

Reads a decimated copy (the COG's overviews, so a remote file needs only a
small download), colors it with the palette stored in the file itself, and
writes a 3:2 PNG or JPEG, chosen by the OUT extension. Values 0-100 use the file's palette. 254 (non-processing
area), 255 (nodata) and anything else above 100 become the background color.

Usage: python make_thumbnail.py SRC OUT.png [--width 1024] [--quality 85]
Needs rasterio, numpy and Pillow. Prints one JSON line for the QC log.
"""
import argparse, hashlib, json, os
import numpy as np
import rasterio
from rasterio.enums import Resampling
from PIL import Image

BG = (226, 230, 234)  # light gray background; the palette's 0 is white


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("src")
    ap.add_argument("out")
    ap.add_argument("--width", type=int, default=1024)
    ap.add_argument("--quality", type=int, default=85)
    a = ap.parse_args()
    W, H = a.width, round(a.width * 2 / 3)

    env = {"GDAL_DISABLE_READDIR_ON_OPEN": "EMPTY_DIR"} if a.src.startswith("http") else {}
    with rasterio.Env(**env), rasterio.open(a.src) as d:
        if d.count != 1 or d.dtypes[0] != "uint8":
            raise SystemExit("expected a single uint8 band")
        scale = min(W / d.width, H / d.height)
        w, h = max(1, round(d.width * scale)), max(1, round(d.height * scale))
        arr = d.read(1, out_shape=(h, w), resampling=Resampling.nearest)
        cmap = d.colormap(1)

    lut = np.zeros((256, 3), np.uint8)
    for v in range(256):
        lut[v] = cmap[v][:3] if v <= 100 else BG
    rgb = lut[arr]

    img = Image.new("RGB", (W, H), BG)
    img.paste(Image.fromarray(rgb), ((W - w) // 2, (H - h) // 2))
    if a.out.lower().endswith(".png"):
        img.save(a.out, "PNG", optimize=True)
    else:
        img.save(a.out, "JPEG", quality=a.quality, optimize=True)

    vals, counts = np.unique(arr, return_counts=True)
    odd = {int(v): int(c) for v, c in zip(vals, counts) if v > 100 and v not in (254, 255)}
    valid = arr <= 100
    data = open(a.out, "rb").read()
    print(json.dumps({
        "out": os.path.basename(a.out), "size": [W, H], "data_px": [w, h],
        "bytes": len(data), "sha256": hashlib.sha256(data).hexdigest(),
        "pct_valid_0_100": round(100 * valid.mean(), 1),
        "pct_canopy_gt0": round(100 * (arr[valid] > 0).mean(), 1) if valid.any() else 0,
        "unexpected_values": odd,
    }))


if __name__ == "__main__":
    main()
