#!/usr/bin/env python3
"""earth.py DIR: writes src/earth_data.blood from Natural Earth's GeoJSON files (public domain) in DIR:
ne_110m_land, ne_110m_glaciated_areas and ne_50m_populated_places_simple (nvkelso/natural-earth-vector, v5.1.2)."""
import json
import os
import sys

STEP = 1  # degrees between the points of the mask, as src/globe.blood has it


def rings(path):
    for f in json.load(open(path, encoding="utf-8"))["features"]:
        g = f["geometry"]
        for poly in g["coordinates"] if g["type"] == "MultiPolygon" else [g["coordinates"]]:
            yield poly


def crossings(polys, lat):
    """The longitudes at which the polygons' rings cross a latitude, in order: between the 1st and 2nd is inside."""
    out = []
    for poly in polys:
        for ring in poly:
            for (x0, y0), (x1, y1) in zip(ring, ring[1:]):
                if (y0 > lat) != (y1 > lat):
                    out.append(x0 + (lat - y0) * (x1 - x0) / (y1 - y0))
    return sorted(out)


def mask(folder):
    land = list(rings(os.path.join(folder, "ne_110m_land.geojson")))
    ice = list(rings(os.path.join(folder, "ne_110m_glaciated_areas.geojson")))
    runs = []
    for j in range(180 // STEP + 1):
        # a hair off the whole degree, which coasts drawn along one would confuse
        lat = max(-89.9, min(89.9, 90 - j * STEP)) + 0.0013
        cuts = [crossings(land, lat), crossings(ice, lat)]
        row = []
        for i in range(360 // STEP + 1):
            lon = max(-179.99, min(179.99, -180 + i * STEP))
            inside = [sum(1 for x in c if x < lon) % 2 == 1 for c in cuts]
            row.append("c" if inside[1] else "b" if inside[0] else "a")
        start = 0
        for i in range(1, len(row) + 1):
            if i == len(row) or row[i] != row[start]:
                runs.append(f"{row[start]}{i - start}")
                start = i
    return "".join(runs)


def clean(s):
    return "".join(c for c in (s or "") if c not in '|;"\\$\n').strip()


def towns(folder):
    d = json.load(open(os.path.join(folder, "ne_50m_populated_places_simple.geojson"), encoding="utf-8"))
    rows = sorted((f["properties"] for f in d["features"]), key=lambda p: (-p["pop_max"], p["nameascii"]))
    out = []
    for p in rows:
        big = p["pop_max"] >= 4_000_000 or (p["adm0cap"] == 1 and p["pop_max"] >= 1_000_000)
        cc = p["iso_a2"] if len(p["iso_a2"] or "") == 2 and p["iso_a2"].isalpha() else ""
        plain = clean(p["nameascii"]) or clean(p["name"])
        out.append(f"{clean(p['name'])}|{plain}|{round(p['latitude'] * 100)}|{round(p['longitude'] * 100)}|{cc}|{int(big)}")
    return ";".join(out)


def main():
    folder = sys.argv[1]
    out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "src", "earth_data.blood")
    with open(out, "w", encoding="utf-8") as f:
        f.write("/// Made by tools/earth.py from Natural Earth (public domain); not edited by hand.\nnamespace weather.globe\n\n")
        f.write("/// The land at every degree, rows from the north pole, each from 180° west to 180° east: runs of sea (a),\n/// land (b) and ice (c), a letter and a length.\n")
        f.write(f'const MASK: str = "{mask(folder)}"\n\n')
        f.write("/// The towns, the largest first: name|name in ASCII|latitude|longitude (hundredths)|country|marked, `;` between.\n")
        f.write(f'const TOWNS: str = "{towns(folder)}"\n')


main()
