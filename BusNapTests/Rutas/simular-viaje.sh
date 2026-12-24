#!/bin/bash
# Mueve la ubicación del simulador por la ruta del GPX, como si fueras en el autobús.
#
# Uso:  BusNapTests/Rutas/simular-viaje.sh [velocidad m/s] [simulador]
#   velocidad: 10 por defecto (≈ 36 km/h, unos 5 min de viaje). 5.5 es un autobús real.
#   simulador: "booted" por defecto (el que esté abierto).
#
# Antes: abre BusNap y elige "Trabajo" (o busca "Walmart Paseo de Montejo").
# Para detener la ruta:  xcrun simctl location booted clear
set -euo pipefail
DIR="$(cd "$(dirname "$0")" && pwd)"
SPEED="${1:-10}"
SIM="${2:-booted}"
POINTS=$(grep -o 'lat="[^"]*" lon="[^"]*"' "$DIR/san-juan-a-paseo-montejo.gpx" | sed -E 's/lat="([^"]*)" lon="([^"]*)"/\1,\2/')
echo "Viaje simulado a $SPEED m/s hacia Walmart Paseo de Montejo…"
xcrun simctl location "$SIM" start --speed="$SPEED" --interval=1 $POINTS
