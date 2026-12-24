# BusNap · Aspectos legales

> Esto es una revisión práctica, no asesoría legal. Antes de publicar en el App Store o cobrar por la app, conviene que lo revise un abogado en México.

## Resumen

BusNap solo usa **paraderos** (con sus números de ruta) de OpenStreetMap. **Es legal mostrarlos**, con dos condiciones, y las dos ya se cumplen en la app:

1. Dar crédito a OpenStreetMap **dentro de la app**: Ajustes → Créditos, y al pie de la búsqueda.
2. No presentar BusNap como app oficial de Va y Ven ni usar su logo: el aviso de app independiente está en Créditos.

`RUTAS_Merida_2.geojson` (origen desconocido, la app no lo usaba) se eliminó del repositorio.

| Tema | Estado hoy | Riesgo | Qué hacer |
|---|---|---|---|
| Datos de OpenStreetMap (ODbL) | Crédito en Créditos y en la búsqueda, con enlace a la licencia | Bajo | Mantenerlo visible |
| Marca "Va y Ven" | Aviso de app independiente en Créditos; sin logo ni colores oficiales | Bajo | Repetir el aviso en la ficha del App Store |
| Números de ruta y nombres de paradas | Se muestran | Bajo | Son hechos; se pueden mostrar |
| Precisión de los datos y fallos de la alarma | Sin aviso en la app | Medio | Términos de uso con exención + textos honestos |
| Ubicación "Siempre" y privacidad | Textos de permiso | Medio | Aviso de privacidad (ley mexicana) + política de privacidad para el App Store |
| Alertas críticas (propuestas 04 y 06) | No implementadas | Alto si se promete | Requieren autorización de Apple; usar AlarmKit como alternativa |
| Mapas de Apple (MapKit) | Se usan | Bajo | No tapar el enlace "Legal" del mapa |

---

## 1. Datos de OpenStreetMap: licencia ODbL 1.0

Los archivos `PARADEROS_MERIDA.geojson` y `RUTAS_Merida.geojson` (de este solo se toman las paradas y sus números de ruta) vienen de OpenStreetMap (exportados con overpass-turbo). La licencia ODbL **permite uso comercial y modificaciones**, a cambio de dos obligaciones:

**a) Atribución visible para quien use la app.** No basta con el README: la persona que usa la app debe poder verla. Texto sugerido, en una pantalla "Acerca de / Créditos" y cerca de la búsqueda de paradas:

> Datos de paradas © colaboradores de OpenStreetMap, disponibles bajo la licencia ODbL. openstreetmap.org/copyright

**b) Compartir igual (share-alike) para la base derivada.** `paradas_merida.json` y `mapa_merida.bin` (el mapa sin conexión) son bases de datos derivadas de OSM y se distribuyen dentro de la app, así que deben ofrecerse también bajo ODbL. Una forma sencilla de cumplirlo: dejar el archivo (o `Data/build_stops.py` y `Data/build_map.py`, que los regeneran) público en el repositorio, con una nota de que esos datos están bajo ODbL.

- La app en sí (el código y el diseño) **no** tiene que ser ODbL; puede tener la licencia que quieras.
- Si mezclas datos de OSM con datos de otra fuente en la misma base, esa otra fuente debe ser compatible con ODbL.

## 2. Marca "Va y Ven" y nombres de rutas

- "Va y Ven" es el nombre comercial del sistema de transporte del Gobierno de Yucatán. Usarlo como marca o logo puede sugerir una afiliación que no existe.
- **Sí se puede:** mostrar números de ruta (R64), nombres de paraderos y cruces ("C-60 x 59"). Son datos de hecho, y nombrar el sistema solo para describirlo es aceptable.
- **No hacer:** usar su logo, sus colores oficiales como identidad, ni frases como "la app de Va y Ven".
- **Aviso sugerido** (en Acerca de y en la descripción del App Store):
  > BusNap es una app independiente. No está afiliada ni respaldada por el Gobierno de Yucatán ni por el sistema Va y Ven.
- **En las propuestas de Figma:** los chips de color por ruta (propuesta 03) deben usar colores propios de BusNap, no los oficiales de cada ruta.
- **Mejor opción a futuro:** preguntar a la autoridad de transporte si publica datos abiertos (por ejemplo, en formato GTFS) y bajo qué licencia.

## 3. Precisión de los datos y responsabilidad por la alarma

- Los datos de OSM son comunitarios y pueden estar desactualizados (paraderos movidos o rutas cambiadas).
- Una alarma puede fallar: sin GPS, con iOS cerrando la app o sin batería.
- **Términos de uso** con exención de responsabilidad, por ejemplo:
  > La información de rutas y paradas puede no estar actualizada. BusNap es una ayuda; no garantiza que te despierte a tiempo en todos los casos.
- **Textos de la app y del App Store:** evitar promesas absolutas como "nunca te pasarás de tu parada". En México, la Ley Federal de Protección al Consumidor prohíbe la publicidad engañosa.
- Las propuestas 03 ("¿La alarma no sonó?") y 06 (estados honestos) ayudan también en lo legal: muestran los límites con transparencia.

## 4. Privacidad y ubicación

**App Store** (lineamientos 5.1.1 y 2.5.4):
- La ubicación en segundo plano está permitida si sirve a una función real; la alarma de bajada lo es.
- Los textos de permiso deben explicar el porqué.
- Hace falta una URL de política de privacidad y llenar la "etiqueta de privacidad" de la ficha.

**México:** la Ley Federal de Protección de Datos Personales en Posesión de los Particulares (nueva versión de 2025) considera la ubicación un dato personal.
- Si los datos **no salen del iPhone** (historial, patrones de la propuesta 08, favoritos), las obligaciones son menores. Aun así, conviene publicar un aviso de privacidad que lo diga.
- Si algo se envía a un servidor (por ejemplo, "Reportar que la alarma no sonó"), necesitas un aviso de privacidad completo: qué datos, para qué, cuánto tiempo y cómo ejercer los derechos ARCO.
- **Recomendación de diseño:** mantener todo en el dispositivo y decirlo en la app ("Tu ubicación no sale de tu iPhone").

## 5. Funciones de Apple que requieren permiso especial

- **Alertas críticas** (mencionadas en las propuestas 04 y 06): necesitan un *entitlement* que Apple aprueba caso por caso, y rara vez se concede a apps que no son de salud o seguridad. **No prometerlas en la UI** sin tenerlo aprobado.
- **AlarmKit (iOS 26):** es la vía prevista para alarmas de terceros que suenan con el iPhone en silencio. Pide autorización al usuario. Es la alternativa realista para las propuestas 04, 05 y 06.
- **Live Activities:** sin restricciones especiales; solo hay que seguir la HIG.

## 6. Mapas, fuentes y recursos del diseño

- **MapKit / Mapas de Apple:** el mapa muestra un enlace "Legal" y el logo de Mapas. No deben quedar tapados por paneles de cristal ni recortados; revisar esto en la propuesta 01.
- **SF Pro y SF Pro Rounded:** su licencia permite usarlas en apps y maquetas para plataformas de Apple. No sirven para material fuera de ese uso, como un sitio web o publicidad impresa.
- **JetBrains Mono** (propuesta 10): licencia OFL, uso libre.
- **Mascota "Napi" e iconos de las propuestas:** dibujos originales hechos para este archivo.
- **Documento de Tim Gabe:** es un resumen propio de un video. Úsalo como referencia interna y cita al autor; no republiques su contenido como si fuera tuyo.

## Checklist antes de publicar

- [x] Pantalla "Acerca de / Créditos" con la atribución de OpenStreetMap y el enlace a la licencia
- [ ] `paradas_merida.json` ofrecido bajo ODbL (archivo o script público)
- [x] `Data/RUTAS_Merida_2.geojson` eliminado del repo
- [ ] Si el repo se hace público: quitarlo también del historial de git
- [x] Aviso de "app independiente, no afiliada a Va y Ven ni al Gobierno de Yucatán"
- [ ] Sin logo ni colores oficiales de Va y Ven
- [ ] Términos de uso con exención sobre la precisión de los datos y los fallos de la alarma
- [ ] Aviso de privacidad (México) y política de privacidad (App Store)
- [ ] Sin mencionar "alertas críticas" en la UI hasta tener el entitlement; usar AlarmKit
- [ ] Enlace "Legal" de Mapas visible en todas las pantallas con mapa
- [ ] Revisión final con un abogado
