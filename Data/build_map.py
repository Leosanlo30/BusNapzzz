#!/usr/bin/env python3
"""Genera BusNap/Resources/Navigation/mapa_merida.bin: el mapa sin conexión.

Uso (desde la raíz del repo):  python3 Data/build_map.py [carpeta-con-descargas]

Baja calles, parques, agua y nombres de zonas de Mérida, Yucatán, desde
OpenStreetMap (Overpass), une los tramos de una misma calle y los simplifica.
Las coordenadas son las de MKMapPoint entre 2 (unos 28 cm).
Datos © colaboradores de OpenStreetMap, licencia ODbL.
"""
import collections
import json
import math
import re
import struct
import subprocess
import sys
import tempfile
from pathlib import Path

OUT = Path(__file__).resolve().parent.parent / "BusNap/Resources/Navigation/mapa_merida.bin"
BOX = (20.83, -89.79, 21.11, -89.48)
ROADS = {"motorway": 0, "trunk": 0, "primary": 1, "secondary": 2, "tertiary": 3,
         "motorway_link": 4, "trunk_link": 4, "primary_link": 4, "secondary_link": 4, "tertiary_link": 4,
         "unclassified": 4, "residential": 4, "living_street": 4, "pedestrian": 5}
PLACES = {"city": 0, "town": 1, "village": 2, "suburb": 2, "quarter": 3, "neighbourhood": 3, "hamlet": 3}
AREAS = 'way["leisure"~"^(park|garden|stadium|sports_centre|golf_course)$"]{b};way["landuse"~"^(cemetery|recreation_ground)$"]{b};' \
        'way["natural"="water"]{b};way["aeroway"="aerodrome"]{b};'
QUERIES = {
    "roads": 'way["highway"~"^(%s)$"]{b};' % "|".join(ROADS),
    "areas": AREAS,
    "places": 'node["place"~"^(%s)$"]{b};' % "|".join(PLACES),
}


def fetch(folder, name):
    path = folder / f"{name}.json"
    if not path.exists():
        query = "[out:json][timeout:90];(" + QUERIES[name].replace("{b}", str(BOX)) + ");out geom qt;"
        subprocess.run(["curl", "-sfL", "-m", "110", "-A", "osm-extract-script/1.0", "--data-urlencode", f"data={query}",
                        "https://overpass-api.de/api/interpreter", "-o", str(path)], check=True)
    return json.loads(path.read_text(encoding="utf-8"))["elements"]


def point(lat, lon):
    s = math.sin(math.radians(lat))
    return (round((lon + 180) / 360 * 2**27), round((0.5 - math.log((1 + s) / (1 - s)) / (4 * math.pi)) * 2**27))


def simplify(points, tolerance):
    """Douglas-Peucker: quita los puntos que no cambian la forma."""
    keep, stack = {0, len(points) - 1}, [(0, len(points) - 1)]
    while stack:
        a, b = stack.pop()
        (ax, ay), (bx, by) = points[a], points[b]
        length = math.hypot(bx - ax, by - ay)
        best, where = tolerance, None
        for i in range(a + 1, b):
            px, py = points[i]
            d = abs((bx - ax) * (ay - py) - (ax - px) * (by - ay)) / length if length else math.hypot(px - ax, py - ay)
            if d > best:
                best, where = d, i
        if where is not None:
            keep.add(where)
            stack += [(a, where), (where, b)]
    return [points[i] for i in sorted(keep)]


def short(name):
    name = " ".join(name.split())
    for long, brief in (("Calle", "C."), ("Avenida", "Av."), ("Boulevard", "Blvd."), ("Bulevar", "Blvd.")):
        name = re.sub(rf"^{long}\s+", brief + " ", name)
    return name


def joined(ways):
    """Une los tramos de la misma calle que comparten un extremo."""
    groups = collections.defaultdict(list)
    for w in ways:
        groups[(ROADS[w["tags"]["highway"]], short(w["tags"].get("name", "")))].append(
            (w["nodes"], [point(g["lat"], g["lon"]) for g in w["geometry"]]))
    for key, parts in groups.items():
        ends = collections.defaultdict(set)
        for i, (nodes, _) in enumerate(parts):
            ends[nodes[0]].add(i), ends[nodes[-1]].add(i)
        used = set()
        for i in range(len(parts)):
            if i in used:
                continue
            used.add(i)
            nodes, pts = list(parts[i][0]), list(parts[i][1])
            for _ in range(2):  # crece por el final, se voltea y crece por el otro lado
                while (nxt := next((j for j in sorted(ends[nodes[-1]]) if j not in used), None)) is not None:
                    used.add(nxt)
                    n, p = parts[nxt]
                    if n[0] != nodes[-1]:
                        n, p = n[::-1], p[::-1]
                    nodes += n[1:]
                    pts += p[1:]
                nodes.reverse(), pts.reverse()
            yield key, pts


def pack(points):
    out = struct.pack("<Hii", len(points), *points[0])
    for (ax, ay), (bx, by) in zip(points, points[1:]):
        out += struct.pack("<hh", bx - ax, by - ay)
    return out


def main():
    folder = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(tempfile.mkdtemp())
    names = {"": 0}
    lines, areas, places = [], [], []

    for (kind, name), pts in joined(fetch(folder, "roads")):
        pts = simplify(pts, 4)
        lines.append(struct.pack("<BH", kind, names.setdefault(name, len(names))) + pack(pts))

    for w in fetch(folder, "areas"):
        tags, pts = w["tags"], [point(g["lat"], g["lon"]) for g in w["geometry"]]
        kind = 1 if tags.get("natural") == "water" else 2 if "aeroway" in tags else 0
        size = (max(p[0] for p in pts) - min(p[0] for p in pts)) * (max(p[1] for p in pts) - min(p[1] for p in pts))
        pts = simplify(pts, 6) if len(pts) > 3 else pts
        if len(pts) > 3 and size > 120 * 120:  # más de unos 35 m por lado
            areas.append(struct.pack("<B", kind) + pack(pts))

    for n in fetch(folder, "places"):
        if name := n["tags"].get("name"):
            places.append((PLACES[n["tags"]["place"]], name, point(n["lat"], n["lon"])))
    places.sort()

    out = b"BNM1" + struct.pack("<IIII", len(names), len(lines), len(areas), len(places))
    for name in names:
        raw = name.encode()
        out += struct.pack("<B", len(raw)) + raw
    out += b"".join(lines) + b"".join(areas)
    for rank, name, (x, y) in places:
        raw = name.encode()
        out += struct.pack("<BiiB", rank, x, y, len(raw)) + raw
    OUT.write_bytes(out)
    print(f"{len(lines)} calles, {len(areas)} áreas, {len(places)} zonas, {len(names)} nombres, {len(out) / 1024:.0f} KB")


main()
