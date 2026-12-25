# BusNap · Aspectos legales

> Esto es una revisión práctica, no asesoría legal. Antes de publicar en el App Store o cobrar por la app, conviene que lo revise un abogado en México.

## Resumen

BusNap usa las **rutas y paradas** que publica la Agencia de Transporte de Yucatán (ATY) en formato GTFS, y de OpenStreetMap las paradas que faltan ahí y el mapa sin conexión. Se muestran con dos condiciones, y las dos ya se cumplen en la app:

1. Dar crédito a la ATY y a OpenStreetMap **dentro de la app**: Ajustes → Créditos, y al pie de la búsqueda.
2. No presentar BusNap como app oficial de Va y Ven ni usar su logo: el aviso de app independiente está en Créditos.

`RUTAS_Merida_2.geojson` (origen desconocido, la app no lo usaba) se eliminó del repositorio.

| Tema | Estado hoy | Riesgo | Qué hacer |
|---|---|---|---|
| Datos de OpenStreetMap (ODbL) | Crédito en Créditos y en la búsqueda, con enlace a la licencia | Bajo | Mantenerlo visible |
| Rutas y paradas de la ATY (GTFS) | Crédito en Créditos y en los términos | Medio | Confirmar con la ATY sus condiciones de uso y si se pueden combinar con ODbL |
| Marca "Va y Ven" | Aviso de app independiente en Créditos; sin logo; cada ruta lleva el color que trae el GTFS | Bajo | Repetir el aviso en la ficha del App Store |
| Números de ruta y nombres de paradas | Se muestran | Bajo | Son hechos; se pueden mostrar |
| Precisión de los datos y fallos de la alarma | Términos de uso en la app | Medio | Mantener textos honestos |
| Ubicación "Siempre" y privacidad | Aviso de privacidad y textos de permiso en la app | Medio | Publicarlo en web y revisar con un abogado los datos del responsable |
| Tonos de alarma (`alarm*.mp3`) | Originales, hechos con `Data/build_sounds.py` | Bajo | Los anteriores, de origen desconocido, siguen en el historial de git |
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
- **Datos oficiales:** la app ya usa el GTFS de la ATY (`Data/build_gtfs.py`). Falta confirmar con ellos bajo qué condiciones se puede usar.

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
- **Recomendación de diseño:** mantener todo en el dispositivo y decirlo en la app ("BusNap no recibe tu ubicación").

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

## 7. Textos y etiqueta de privacidad

- **Textos:** `BusNap/Resources/Legal/privacidad.md` y `terminos.md`. Se leen en la app sin internet (Configuración → Acerca de, y al pie de la guía). `python3 Data/build_legal.py` hace con ellos las páginas de `docs/`.
- **Qué piden:** el aviso sigue el artículo 15 de la LFPDPPP (texto vigente, reforma DOF 14-11-2025) y el lineamiento 5.1.1(i) de Apple.
- **Etiqueta de privacidad en App Store Connect:** "No se recopilan datos". Apple aclara que lo que solo se procesa en el iPhone no cuenta como recopilado, y que lo que recibe Apple por MapKit no lo declara el desarrollador. Si algún día se agrega un servidor, analítica o anuncios, cambian la etiqueta, el aviso y `PrivacyInfo.xcprivacy`.
- **No decir "tu ubicación no sale de tu iPhone":** con internet, Mapas de Apple recibe los puntos para calcular rutas. Lo correcto es "BusNap no recibe tu ubicación".
- **Licencia:** se usa el contrato estándar de Apple (EULA), así no hace falta uno propio. Los términos solo agregan los avisos de la alarma.

## Checklist antes de publicar

- [x] Pantalla "Acerca de / Créditos" con la atribución de OpenStreetMap y el enlace a la licencia
- [ ] Confirmar con la ATY las condiciones de uso de su GTFS
- [x] Datos derivados de OpenStreetMap ofrecidos bajo ODbL (`Data/README.md`, archivos y scripts públicos)
- [x] `Data/RUTAS_Merida_2.geojson` eliminado del repo
- [ ] Decidir si se quita también del historial de git: el repo es público y ahí sigue (`dd28f2e`)
- [x] Aviso de "app independiente, no afiliada a Va y Ven ni al Gobierno de Yucatán"
- [x] Sin logo de Va y Ven; los recorridos GPX de prueba no van dentro de la app
- [x] Términos de uso con los límites de la alarma y de los datos
- [x] Aviso de privacidad con nombre y correo del responsable
- [ ] Revisar con un abogado qué otros datos del responsable debe llevar el aviso (LFPDPPP, art. 15)
- [ ] Publicar `docs/` y poner las direcciones de privacidad y soporte en App Store Connect
- [x] `PrivacyInfo.xcprivacy` en la app y en el widget
- [x] Sin mencionar "alertas críticas" en la UI
- [x] Enlace "Legal" de Mapas visible en el mapa principal (lo cuida `testLegalIsReachable`)
- [x] Tonos de alarma originales (`Data/build_sounds.py`)
- [ ] Repetir el aviso de app independiente en la ficha del App Store
- [ ] Revisión final con un abogado
