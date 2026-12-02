"""Post-`portolan add` fixer for one region collection (standard library only).

Run it from publish.ps1 after the per-year `add` commands. Safe to rerun.
  1. Items: datetime -> null, start_datetime/end_datetime -> the calendar year.
  2. Items: delete the baseline <year>.thumb.jpg file and its thumbnail asset.
  3. Collection: temporal extent -> first Jan 1 to last Dec 31.
  4. Collection: thumbnail asset -> ./thumbnail.png (the palette render), with
     file:size and file:checksum (multihash sha2-256, as Portolan writes it).
Prints one JSON line.
"""
import argparse, hashlib, json, os, re, sys


def load(p):
    with open(p, encoding="utf-8") as f:
        return json.load(f)


def save(p, d):
    with open(p, "w", encoding="utf-8", newline="\n") as f:
        json.dump(d, f, indent=2, ensure_ascii=False)
        f.write("\n")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--catalog", required=True)
    ap.add_argument("--region", required=True)
    a = ap.parse_args()
    root = os.path.join(a.catalog, "v2025-6", a.region)
    # Only year folders that `add` has already turned into an item (add-one leaves the others bare).
    years = sorted(d for d in os.listdir(root)
                   if re.fullmatch(r"\d{4}", d) and os.path.isfile(os.path.join(root, d, d + ".json")))
    if not years:
        sys.exit("no added items (no <year>/<year>.json) in " + root)
    thumbs_removed = 0
    for y in years:
        p = os.path.join(root, y, y + ".json")
        item = load(p)
        pr = item["properties"]
        pr["datetime"] = None
        pr["start_datetime"] = y + "-01-01T00:00:00Z"
        pr["end_datetime"] = y + "-12-31T23:59:59Z"
        for k in [k for k, v in item.get("assets", {}).items() if "thumbnail" in v.get("roles", [])]:
            href = item["assets"].pop(k).get("href", "")
            f = os.path.join(root, y, os.path.basename(href))
            if os.path.isfile(f):
                os.remove(f)
            thumbs_removed += 1
        save(p, item)

    cp = os.path.join(root, "collection.json")
    col = load(cp)
    col["extent"]["temporal"]["interval"] = [[years[0] + "-01-01T00:00:00Z", years[-1] + "-12-31T23:59:59Z"]]
    thumb = os.path.join(root, "thumbnail.png")
    has_thumb = os.path.isfile(thumb)
    if has_thumb:
        data = open(thumb, "rb").read()
        col.setdefault("assets", {})["thumbnail"] = {
            "href": "./thumbnail.png",
            "type": "image/png",
            "file:size": len(data),
            "file:checksum": "1220" + hashlib.sha256(data).hexdigest(),
            "roles": ["thumbnail"],
        }
    save(cp, col)
    print(json.dumps({"region": a.region, "items": len(years), "first": years[0], "last": years[-1],
                      "item_thumbs_removed": thumbs_removed, "collection_thumbnail": has_thumb}))


if __name__ == "__main__":
    main()
