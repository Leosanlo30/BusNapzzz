#!/usr/bin/env python3
"""Genera BusNap/Resources/Navigation/paradas_merida.json, las paradas del buscador.

Uso (desde la raíz del repo):  python3 Data/build_stops.py
Antes: python3 Data/build_gtfs.py --descargar  (las paradas oficiales).

Las paradas oficiales salen del GTFS de la ATY (rutas_merida.json), con las
rutas que pasan por cada una. De OpenStreetMap quedan solo las que no tienen
una parada oficial a menos de 25 m (colectivos y paradas sin registrar).
Filtra Mérida, Yucatán (los GeoJSON originales incluyen Mérida, España),
une las rutas a cada parada y elimina duplicados.
Datos © colaboradores de OpenStreetMap, licencia ODbL; paradas oficiales de la ATY.
"""
import json
import math
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
OUT = HERE.parent / "BusNap/Resources/Navigation/paradas_merida.json"
NETWORK = HERE.parent / "BusNap/Resources/Navigation/rutas_merida.json"
# Una parada de OpenStreetMap a esta distancia de una oficial es la misma.
SAME_STOP_METERS = 25
WEST, EAST, SOUTH, NORTH = -90.0, -89.3, 20.7, 21.4


def meters(a, b):
    dy = (a[0] - b[0]) * 111_320
    dx = (a[1] - b[1]) * 111_320 * math.cos(math.radians(a[0]))
    return math.hypot(dx, dy)


def points(name):
    for f in json.loads((HERE / name).read_text(encoding="utf-8"))["features"]:
        if f["geometry"]["type"] != "Point":
            continue
        lon, lat = f["geometry"]["coordinates"][:2]
        if WEST < lon < EAST and SOUTH < lat < NORTH:
            yield f["properties"], round(lat, 6), round(lon, 6)


def short_route(tags):
    """'R901 - Origen => Destino' queda en 'R901': cabe en una fila."""
    name = " ".join((tags.get("name") or tags.get("ref") or "").split())
    code = re.match(r"R\d+", name)
    return code.group() if code else name.split(" => ")[0].strip()


def clean_name(raw):
    """'Paradero Va y Ven: Gran Plaza_2795' queda en ('Gran Plaza', '2795')."""
    name = " ".join((raw or "").split())
    name = re.sub(r"^(Paradero|Parada|Estación)\s+(IE-TRAM\s*\(Va y Ven\)|Va y Ven\s*\(IE-TRAM\)|IE-TRAM|Va[ -]y[ -]ven)\s*:\s*", "", name, flags=re.I)
    code = re.search(r"\s*_(\d{3,4})$", name)
    if code:
        name = name[:code.start()]
    return re.sub(r"_0(\d)$", r" \1", name).strip(), code.group(1) if code else ""


stops = {}
for props, lat, lon in points("PARADEROS_MERIDA.geojson"):
    name, code = clean_name(props.get("name"))
    stops[props["@id"]] = {"id": props["@id"], "n": name, "c": code, "a": lat, "o": lon, "r": set()}

for props, lat, lon in points("RUTAS_Merida.geojson"):
    sid = props["@id"]
    name, code = clean_name(props.get("name"))
    stop = stops.setdefault(sid, {"id": sid, "n": name, "c": code, "a": lat, "o": lon, "r": set()})
    for rel in props.get("@relations", []):
        route = short_route(rel.get("reltags", {}))
        if route:
            stop["r"].add(route)

# 'R31 C-63 x 56': la ruta viene escrita en el nombre.
for s in stops.values():
    found = re.match(r"(R\d+)\s+(?=\S)", s["n"])
    if found:
        s["r"].add(found.group(1))
        s["n"] = s["n"][found.end():]

# Sin nombre ni ruta no hay forma de encontrarla al buscar.
kept = []
for s in sorted(stops.values(), key=lambda s: s["id"]):
    if not s["n"] and not s["r"]:
        continue
    twin = next((k for k in kept if k["n"] == s["n"] and k["r"] == s["r"]
                 and meters((k["a"], k["o"]), (s["a"], s["o"])) < 15), None)
    if twin is None:
        kept.append(s)

# Paradas oficiales (ATY) con sus rutas; sustituyen a las de OpenStreetMap cercanas.
official = []
if NETWORK.exists():
    network = json.loads(NETWORK.read_text(encoding="utf-8"))
    served = [set() for _ in network["stops"]]
    for pattern in network["patterns"]:
        for index in pattern["s"]:
            served[index].add(network["routes"][pattern["r"]]["n"])
    official = [{"id": f"aty/{s['id']}", "n": s["n"], "c": s["c"], "a": s["a"], "o": s["o"], "r": served[i]}
                for i, s in enumerate(network["stops"])]

def near_official(stop):
    return any(abs(o["a"] - stop["a"]) < 0.0005 and abs(o["o"] - stop["o"]) < 0.0005
               and meters((o["a"], o["o"]), (stop["a"], stop["o"])) < SAME_STOP_METERS for o in official)

kept = official + [s for s in kept if not near_official(s)]
rows = [{**s, "r": sorted(s["r"], key=lambda r: (len(r), r))} for s in kept]
out = Path(sys.argv[1]) if len(sys.argv) > 1 else OUT
out.write_text(json.dumps(rows, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
print(f"{len(rows)} paradas, {out.stat().st_size / 1024:.0f} KB, {sum(1 for r in rows if r['r'])} con ruta, {sum(1 for r in rows if not r['n'])} sin nombre")
