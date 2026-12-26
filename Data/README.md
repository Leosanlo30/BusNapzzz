# Datos de BusNap

## De la Agencia de Transporte de Yucatán (ATY)

- `BusNap/Resources/Navigation/rutas_merida.json`: rutas, recorridos y paradas oficiales. Lo genera `Data/build_gtfs.py` a partir del GTFS que publica la ATY.

También trae los horarios programados. La ATY los publica por temporada, así que vencen: cuando pasa la fecha, BusNap deja de mostrarlos y sigue funcionando sin ellos. Para renovarlos:

```sh
python3 Data/build_gtfs.py --descargar
```

Los del paquete actual (GTFS 12.5) cubren entre semana hasta el 7 de enero de 2027.

Estos datos son de la ATY y la licencia de abajo no los cubre. BusNap es una app independiente, no afiliada a la ATY.

## De OpenStreetMap

Estos archivos se derivan de OpenStreetMap, © colaboradores de OpenStreetMap, y se ofrecen bajo la [Open Database License (ODbL) 1.0](https://opendatacommons.org/licenses/odbl/1-0/):

- `Data/PARADEROS_MERIDA.geojson` y `Data/RUTAS_Merida.geojson`: exportaciones de OpenStreetMap.
- `BusNap/Resources/Navigation/mapa_merida.bin`: el mapa sin conexión. Lo genera `Data/build_map.py`, que describe su formato.
- `BusNap/Resources/Navigation/paradas_merida.json`: las paradas del buscador. La genera `Data/build_stops.py` y combina las dos fuentes: las que empiezan con `aty/` son de la ATY y las demás, de OpenStreetMap.

Puedes copiarlos, modificarlos y compartirlos si das crédito a OpenStreetMap y conservas la misma licencia. La ODbL cubre solo estos datos, no el código ni el diseño de BusNap.

## Hechos para BusNap

- `BusNap/Resources/Guide/guia.mp4` y `guia.json`: el video de la primera vez y sus textos. Los graba `Data/build_guide_video.py` con la app en el simulador. El mapa que se ve es el de OpenStreetMap, con su crédito en pantalla, y las rutas son de la ATY.
