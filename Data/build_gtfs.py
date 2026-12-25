#!/usr/bin/env python3
"""Genera BusNap/Resources/Navigation/rutas_merida.json a partir del GTFS de la ATY.

Uso (desde la raíz del repo):
    python3 Data/build_gtfs.py --descargar        # baja el GTFS más reciente
    python3 Data/build_gtfs.py ruta/al/gtfs.zip   # usa un .zip ya descargado

Datos: Agencia de Transporte de Yucatán (ATY), publicados en formato GTFS.
BusNap es una app independiente y no está afiliada a la ATY.

Formato de salida (JSON, claves cortas para que pese poco):
    feed:     versión, vigencia y publicador del GTFS.
    routes:   [{n: "R50", l: nombre largo, c: color, t: color del texto}]
    stops:    [{id, n: nombre, c: número pintado, a: latitud, o: longitud}]
    patterns: un recorrido por ruta, sentido y lista de paradas:
              {r: índice de ruta, h: letrero, s: [índices de parada],
               m: [metros desde el inicio del trazo hasta cada parada],
               p: trazo simplificado en enteros de 1e-5 grados; el primer par
                  es absoluto y los demás son diferencias con el anterior}
"""
import collections
import csv
import io
import json
import math
import re
import sys
import tempfile
import urllib.request
import zipfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
OUT = HERE.parent / "BusNap/Resources/Navigation/rutas_merida.json"
GTFS_URL = "https://transit-scheduler.com/api/export-gtfs/latest"
# Mérida y su zona metropolitana (el GTFS también trae Valladolid y Tizimín).
WEST, EAST, SOUTH, NORTH = -90.0, -89.3, 20.7, 21.4
# Tolerancia al simplificar el trazo: no se nota en el mapa.
SIMPLIFY_METERS = 3.0


def read(archive, name):
    with archive.open(name) as raw:
        yield from csv.DictReader(io.TextIOWrapper(raw, encoding="utf-8-sig"))


def clean_name(raw, code):
    """'Plaza Odara_2147' queda en 'Plaza Odara'."""
    name = " ".join((raw or "").split())
    name = re.sub(rf"\s*_{re.escape(code)}$", "", name)
    name = re.sub(r"\s*_\d{2,5}$", "", name)
    # "R105 C-69 x 58": la ruta ya se muestra aparte.
    return re.sub(r"^R\d+(?:\.\d+)?\s+(?=\S)", "", name).strip()


def project(lat, lon, lat0):
    """Metros en un plano local: basta para distancias de una ciudad."""
    return lon * 111_320 * math.cos(math.radians(lat0)), lat * 111_320


def simplify(points, tolerance):
    """Douglas-Peucker sobre puntos ya proyectados; devuelve índices."""
    keep = {0, len(points) - 1}
    stack = [(0, len(points) - 1)]
    while stack:
        first, last = stack.pop()
        (x1, y1), (x2, y2) = points[first], points[last]
        dx, dy = x2 - x1, y2 - y1
        length = math.hypot(dx, dy)
        worst, index = 0.0, None
        for i in range(first + 1, last):
            px, py = points[i]
            if length == 0:
                d = math.hypot(px - x1, py - y1)
            else:
                d = abs(dy * px - dx * py + x2 * y1 - y2 * x1) / length
            if d > worst:
                worst, index = d, i
        if index is not None and worst > tolerance:
            keep.add(index)
            stack += [(first, index), (index, last)]
    return sorted(keep)


def locate(points, cumulative, point, start, near=30.0):
    """Metros a lo largo del trazo hasta la parada, sin retroceder de `start`.

    Si el camión pasa dos veces cerca (rutas en circuito), toma la primera
    pasada a menos de `near` metros y no la más cercana de todas: así una
    parada no salta al final del recorrido y arrastra a las siguientes.
    """
    candidates = []
    px, py = point
    for i in range(len(points) - 1):
        (x1, y1), (x2, y2) = points[i], points[i + 1]
        dx, dy = x2 - x1, y2 - y1
        seg = dx * dx + dy * dy
        t = 0.0 if seg == 0 else max(0.0, min(1.0, ((px - x1) * dx + (py - y1) * dy) / seg))
        along = cumulative[i] + t * math.sqrt(seg)
        if along + 1 >= start:
            candidates.append((math.hypot(px - (x1 + t * dx), py - (y1 + t * dy)), along))
    if not candidates:
        return start, math.inf
    first = next((i for i, (d, _) in enumerate(candidates) if d < near), None)
    if first is None:
        d, along = min(candidates)
        return along, d
    stretch = [candidates[first]]
    for d, along in candidates[first + 1:]:
        if d >= near * 2:
            break
        stretch.append((d, along))
    d, along = min(stretch)
    return along, d


def inside(lat, lon):
    return WEST < lon < EAST and SOUTH < lat < NORTH


def build(zip_path):
    archive = zipfile.ZipFile(zip_path)
    feed = next(read(archive, "feed_info.txt"), {})
    routes = {r["route_id"]: r for r in read(archive, "routes.txt")}
    stops = {s["stop_id"]: s for s in read(archive, "stops.txt")}
    trips = {t["trip_id"]: t for t in read(archive, "trips.txt")}

    sequences = collections.defaultdict(list)
    for row in read(archive, "stop_times.txt"):
        sequences[row["trip_id"]].append((int(row["stop_sequence"]), row["stop_id"]))

    # Un recorrido por ruta, letrero y lista de paradas; el trazo, el más usado.
    patterns = collections.defaultdict(collections.Counter)
    for trip_id, seq in sequences.items():
        trip = trips.get(trip_id)
        if not trip or trip["route_id"] not in routes:
            continue
        ids = tuple(stop for _, stop in sorted(seq))
        if len(ids) < 2 or not all(inside(float(stops[s]["stop_lat"]), float(stops[s]["stop_lon"])) for s in ids):
            continue
        patterns[(trip["route_id"], trip["trip_headsign"], ids)][trip["shape_id"]] += 1

    shapes = collections.defaultdict(list)
    for row in read(archive, "shapes.txt"):
        shapes[row["shape_id"]].append((int(row["shape_pt_sequence"]), float(row["shape_pt_lat"]), float(row["shape_pt_lon"])))

    route_index, stop_index = {}, {}
    out_routes, out_stops, out_patterns = [], [], []
    worst_offset, offsets = 0.0, []

    def route_ref(route_id):
        if route_id not in route_index:
            r = routes[route_id]
            route_index[route_id] = len(out_routes)
            out_routes.append({"n": r["route_short_name"].strip(), "l": " ".join(r["route_long_name"].split()),
                               "c": (r.get("route_color") or "1E5AA8").upper(), "t": (r.get("route_text_color") or "FFFFFF").upper()})
        return route_index[route_id]

    def stop_ref(stop_id):
        if stop_id not in stop_index:
            s = stops[stop_id]
            stop_index[stop_id] = len(out_stops)
            out_stops.append({"id": stop_id, "n": clean_name(s["stop_name"], stop_id), "c": stop_id,
                              "a": round(float(s["stop_lat"]), 6), "o": round(float(s["stop_lon"]), 6)})
        return stop_index[stop_id]

    ordered = sorted(patterns.items(), key=lambda item: (item[0][0], item[0][1], len(item[0][2])))
    for (route_id, headsign, ids), shape_counts in ordered:
        shape_id = shape_counts.most_common(1)[0][0]
        raw = [(lat, lon) for _, lat, lon in sorted(shapes.get(shape_id, []))]
        if len(raw) < 2:
            continue
        lat0 = raw[0][0]
        projected = [project(lat, lon, lat0) for lat, lon in raw]
        kept = simplify(projected, SIMPLIFY_METERS)
        line = [raw[i] for i in kept]
        points = [projected[i] for i in kept]
        cumulative = [0.0]
        for a, b in zip(points, points[1:]):
            cumulative.append(cumulative[-1] + math.dist(a, b))

        alongs, along = [], 0.0
        for stop_id in ids:
            s = stops[stop_id]
            along, offset = locate(points, cumulative, project(float(s["stop_lat"]), float(s["stop_lon"]), lat0), along)
            alongs.append(round(along))
            offsets.append(offset)
            worst_offset = max(worst_offset, offset)

        encoded, previous = [], (0, 0)
        for lat, lon in line:
            current = (round(lat * 1e5), round(lon * 1e5))
            encoded += [current[0] - previous[0], current[1] - previous[1]]
            previous = current

        out_patterns.append({"r": route_ref(route_id), "h": " ".join(headsign.split()),
                             "s": [stop_ref(s) for s in ids], "m": alongs, "p": encoded})

    data = {
        "feed": {"publisher": feed.get("feed_publisher_name", ""), "version": feed.get("feed_version", ""),
                 "start": feed.get("feed_start_date", ""), "end": feed.get("feed_end_date", "")},
        "routes": out_routes, "stops": out_stops, "patterns": out_patterns,
    }
    offsets.sort()
    stats = {"rutas": len(out_routes), "paradas": len(out_stops), "recorridos": len(out_patterns),
             "puntos": sum(len(p["p"]) // 2 for p in out_patterns),
             "parada_a_trazo_p95_m": round(offsets[int(len(offsets) * 0.95)]), "max_m": round(worst_offset)}
    return data, stats


def main():
    args = sys.argv[1:]
    if args == ["--descargar"]:
        target = Path(tempfile.mkdtemp()) / "gtfs.zip"
        request = urllib.request.Request(GTFS_URL, headers={"User-Agent": "BusNap-data-build"})
        with urllib.request.urlopen(request, timeout=120) as response:  # noqa: S310
            target.write_bytes(response.read())
        zip_path = target
    elif len(args) == 1:
        zip_path = Path(args[0])
    else:
        sys.exit(__doc__)

    data, stats = build(zip_path)
    OUT.write_text(json.dumps(data, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    print(f"{OUT.name}: {OUT.stat().st_size / 1024:.0f} KB, GTFS {data['feed']['version']}, {stats}")


if __name__ == "__main__":
    main()
