# Guía de diseño de BusNap

Diciembre de 2026. Léela antes de cualquier cambio visual. Si un cambio la contradice, primero se corrige la guía y se dice por qué.

**La prueba que manda:** si alguien con sueño, de pie y con una mano no entiende la pantalla en 2 segundos, la pantalla está mal. No se arregla con una explicación, se arregla quitando cosas.

## 1. Qué es BusNap

- **Trabajo central:** decirle dónde te bajas y que te despierte antes.
- **Momento que nunca puede fallar:** que la alarma suene a tiempo. Ninguna mejora visual lo hace más lento ni menos claro.
- **Modelo mental:** un despertador que suena por lugar, no por hora. Por eso la app se parece más a Reloj que a un mapa.
- **Emoción:** calma durante el viaje, claridad al despertar.

## 2. Principios de Apple y cómo se cumplen aquí

Los ocho principios son los de [Design principles](https://developer.apple.com/design/human-interface-guidelines/design-principles) (vigentes desde el 8 de junio de 2026).

| Principio | Qué pide Apple | Regla en BusNap |
|---|---|---|
| Propósito | Enfocarse en lo que más importa | Cada pantalla lleva a poner la alarma, a dormir o a despertar |
| Autonomía | No estorbar y perdonar errores | Iniciar, terminar y borrar se pueden deshacer |
| Responsabilidad | Decir qué hace la app y por qué | El permiso "Siempre" se pide al iniciar un viaje, con su razón |
| Familiaridad | Usar lo que la gente ya conoce | Listas, menús, pestañas, buscador y gestos del sistema |
| Flexibilidad | Diseñar para todos | Letra grande, VoiceOver, claro y oscuro, reducir movimiento |
| Sencillez | Solo lo necesario, con jerarquía | Un botón principal y una cifra protagonista por pantalla |
| Oficio | Cuidar cada detalle | Se revisa con capturas, no solo con código |
| Encanto | Emoción sin decorar de más | Un solo momento memorable: el amanecer de la alarma |

## 3. Estructura

Tres pestañas. La gente las ve, las lee y las alcanza con el pulgar.

| Lugar | Pregunta que responde | Acción principal |
|---|---|---|
| **Inicio** | ¿A dónde voy? | Iniciar el viaje sugerido |
| **Mapa** | ¿Dónde está mi parada? | Tocar el punto donde te bajas |
| **Ajustes** | ¿Está todo listo para despertarme? | Revisar permisos y alarma |
| Hoja **Preparar** | ¿Cómo llego y cuándo me despierta? | Iniciar viaje |
| **Viaje** (pantalla completa) | ¿Qué hago ahora? | Ninguna: dormir |
| **Alarma** (pantalla completa) | ¿Me bajo ya? | Deslizar |

Reglas:

- Desde un lugar guardado hasta la alarma puesta: **2 toques como máximo**, y 1 con el viaje sugerido, el widget o Siri.
- **El viaje se lee como un horario:** una línea del color de la ruta (la misma del mapa) con su ícono, lo que toca hacer y, a la derecha, la hora. Primero qué hacer y luego a qué hora: el ícono y el texto quedan juntos, y las horas se comparan en su propia columna. Si ningún paso tiene hora, no queda hueco. Si el camión ya no pasa, se dice en coral y no se promete una hora de llegada. Si hay muchos pasos se deslizan solo ellos; el mapa, las rutas e "Iniciar viaje" no se mueven.
- **Mientras se busca, el hueco ya tiene la forma de lo que viene** y los datos caen en su lugar, sin ruedita. El mapa dibuja solo rutas que de verdad se revisaron, y se dice qué falta: "Buscando tu ubicación…".
- **En Preparar todo se elige con un toque:** cómo viajas, cuándo te aviso y cómo suena van a la vista, en bandas de botones. Nunca en menús. Es parte de lo que distingue a BusNap.
- **Las rutas van de la más rápida a la más lenta**, con la hora programada, y la primera ya viene elegida. Al cambiar, una ruta se funde con la otra en 0.35 s.
- **Lo que se camina va punteado y por las calles**, por el camino más corto, en el mapa, en el viaje y en los pasos. También cuando todo el viaje es a pie. Nunca una línea recta que atraviesa manzanas.
- **Los minutos a pie salen de ese camino.** A qué hora salir no se dice: el horario es el programado y no se puede asegurar.
- **El mapa de Preparar se agranda con un toque** y llena la hoja: ahí se mueve y se acerca. Las rutas e "Iniciar viaje" siguen a la vista.
- **Donde no hay rutas, BusNap las aprende contigo.** Se dice en Preparar, con su interruptor, que gasta más batería y que se queda en el iPhone. La alarma suena igual desde el primer viaje.
- **Una ruta aprendida no promete horas:** dice cuánto tardó, no cuándo pasa. Avisa por minutos hasta el cuarto viaje; las paradas las acepta la persona.
- **La estrella es tu favorito:** vacía lo guarda; llena abre su nombre, ícono y color.
- **Un reciente se reconoce solo:** dice qué rutas pasan o qué parada queda cerca. Nunca un código postal suelto ni el mismo lugar dos veces.
- **Recientes se borra completo con "Borrar"**, a la vista y con "Deshacer". Uno solo, deslizando.
- **"Vas seguido" sale con tres llegadas**, y la estrella lo pasa a Mis lugares, con "Deshacer".
- **"Tu semana" aparece solo si viajaste.** Cuenta viajes por día; no hay metas, rachas ni regaños. Si te pasaste de parada, no dice "tranquilos". Al tocarla se ven tus boletos.
- **Al llegar se imprime tu boleto, "Ventana":** lo que se ve desde tu asiento con cuánto viajaste y, abajo, dónde subiste, dónde bajaste, tu ruta y el día. Las rayas de la calle van en el color de la ruta y el cielo es el de la hora en que llegaste: amanecer, día, atardecer o noche. Las paradas solo se ven en ese momento; el boleto que se queda en "Tu semana" lleva ruta, día y minutos, y se borra a las dos semanas. En un teléfono chico, con letra muy grande o si te pasaste, no se imprime: se dice con texto. En un iPhone mini, tampoco con un hito.
- **En la pantalla de bloqueo, el viaje es una sola tarjeta:** arriba qué pasa, en medio tu camino y abajo el bloque de tu ruta. De un momento a otro nada cambia de lugar, de fondo ni de letra: en camino avanza el camión, al sonar se enciende la campana y al llegar sale tu boleto de detrás del bloque. Antes cada momento tenía su propio diseño y parecían tres avisos distintos. El widget de Inicio, con un viaje en curso, usa el mismo bloque.
- **Por la línea va quien se mueve:** tú mientras caminas o esperas, y el camión solo cuando ya vas en él.
- **El boleto es para ti:** no lleva botón de compartir, ni al llegar ni en "Tus boletos".
- **El logo firma, no adorna:** arriba de Inicio, en "Tu semana" y al llegar, donde la palomita se vuelve el logo. No se toca y no lleva vidrio.
- **Lo elegido se ve por su borde de agua**, sin relleno ni palomita: el único relleno fuerte es el del botón principal. Al cambiar, el borde se desliza de una opción a la otra, igual en todas las bandas.
- **Editar y borrar se mueven igual en todo Inicio:** con el mismo resorte, la fila se cierra en su lugar y "Deshacer" la vuelve a abrir.
- **El viaje va por tramos: camina, espera, duerme, baja.** Una sola cifra grande dice lo de ahora (minutos a pie, minutos según el horario, paradas, metros) y la barra se llena solo cuando avanzas. El mapa se acerca donde toca hacer algo y, dormido, se oscurece y se queda quieto. Nunca se dibuja un camión que no sabemos dónde viene.
- **El mapa del viaje te sigue hasta que lo mueves.** Entonces aparece el botón para centrarlo, y se va al tocarlo.
- La hoja Preparar es la misma, vengas de donde vengas. Se cierra con "Cancelar" o deslizando.
- Nunca dos hojas encimadas ([Sheets](https://developer.apple.com/design/human-interface-guidelines/sheets)). Guardar un lugar es una página dentro de la hoja.
- La pestaña es para navegar, no para ejecutar acciones ([Tab bars](https://developer.apple.com/design/human-interface-guidelines/tab-bars)).
- Una opción vive en un solo sitio. Lo que cambia por viaje va en Preparar; lo que casi nunca cambia, en Ajustes ([Settings](https://developer.apple.com/design/human-interface-guidelines/settings)).
- La app abre directo. Sin pantalla de carga decorativa ([Launching](https://developer.apple.com/design/human-interface-guidelines/launching)).
- **La primera vez es un solo video**, no pantallas para deslizar: la app de verdad, de buscar tu parada a llegar, en menos de 40 s. Es opcional ("Empezar" está desde el inicio), viene dentro de la app y se vuelve a ver en Ajustes. Sale de [Malewicz](https://www.youtube.com/watch?v=x7u5svOkLZY) (un video corto y saltable en vez de carrusel) y [Tim Gabe](https://www.youtube.com/watch?v=Aa89MC8jX2c) (lo más corto posible hasta el valor; largo solo si pide datos que la app necesita). Si cambia una pantalla que sale ahí, se vuelve a grabar: `Data/build_guide_video.py`.

## 4. Paleta: del cenote al sol

Agua quieta para descansar, sol para despertar. No es azul porque los camiones del Va y Ven lo son y BusNap es independiente. **Domina el blanco o el negro, según el modo; hay poco color y cada uno informa.** Por qué y de dónde sale: `COLOR.md`.

| Nombre | Oscuro | Claro | Su único trabajo |
|---|---|---|---|
| **Agua** (`link`, `choice`, `safe`) | `#5FD4CF` | `#0A6B6E` | Se puede tocar, lo elegido (borde), tus viajes y "te sigo" |
| **Sol** (`action`, `sunrise`) | `#FFC233` | `#FFC233` | Tu alarma: ponerla, la hora en que suena y cuando suena |
| **Sol para texto** (`wake`) | `#FFC233` | `#8A5200` | La hora de la alarma escrita |
| **Cenote** (`night`) | `#06191D` | `#06191D` | Fondo del viaje y texto sobre el sol. Su tono claro (`cenote`), solo en la tarjeta de tu viaje |
| **Coral** (`danger`) | `#FF8F7D` | `#B3261E` | Algo falla, se borra o se termina |
| Color de la ruta | el oficial | el oficial | Su número, su línea y el bloque de la tarjeta del viaje (`RouteTones` lo ajusta para que siempre se lea). En el mapa la línea lleva un borde fino, claro de noche y oscuro de día, para que cualquier color se vea |
| Apoyo (`muted`) | `#A8AFB0` | `#555E60` | Texto secundario |
| Fondo (`ground`) | `#000000` | `#FFFFFF` | Inicio, Preparar y Ajustes |
| Tarjeta (`surface`) | `#171A1A` | `#F3F6F6` | Filas y tarjetas |
| Banda (`card`) | `#232728` | `#EAEEEE` | Bandas de opciones y botones de apoyo |
| Tarjeta del viaje (`notice`) | `#101415` | `#FFFFFF` | El fondo del aviso en la pantalla de bloqueo, igual en camino, al sonar y al llegar |
| Papel (`paper`) | `#FFFDF8` | `#FFFDF8` | La hoja de llegada y los boletos. Es papel: igual de día y de noche |

Los grises son neutros: los del sistema tiran a morado y no combinaban con el agua. El tema es el del iPhone; no hay selector propio ([Dark Mode](https://developer.apple.com/design/human-interface-guidelines/dark-mode) pide evitarlo).

Reglas:

- Un color, un significado ([Color](https://developer.apple.com/design/human-interface-guidelines/color)). Si algo amarillo no trata de la alarma, está mal. La excepción es una ruta que ya es amarilla, como la R71.
- Un solo bloque de color por pantalla. En Inicio, la tarjeta de tu viaje.
- El color pequeño informa: si se quita y no se pierde un dato, sobra.
- El estado nunca depende solo del color: lleva ícono o texto.
- Texto ≥ 4.5:1; íconos y bordes ≥ 3:1. Lo comprueban `PaletteTests` y `RouteTonesTests`, este con las 159 rutas.
- Los tokens viven en `Shared/Palette.swift`. No se escriben colores sueltos en las vistas.

## 5. Estilo

- **Letra:** SF Pro con los estilos del sistema (crecen con Dynamic Type). Solo la cifra del viaje usa tamaño propio, condensada, como letrero de camión. El boleto es un impreso: lleva Avenir Next, que viene con iOS y también crece con Dynamic Type.
- **Espacios:** múltiplos de 4 (`Space`). Lo que va junto, cerca. Primero espacio, después cajas.
- **Esquinas:** `Radius`; los botones son cápsulas.
- **Botón principal:** `PrimaryButton`, 56 pt, abajo, de lado a lado, color sol. **Uno por pantalla.** Apple permite uno o dos ([Buttons](https://developer.apple.com/design/human-interface-guidelines/buttons)); aquí, uno.
- **Todo lo que se toca:** 44 × 44 pt o más ([Accessibility](https://developer.apple.com/design/human-interface-guidelines/accessibility)).
- **Vidrio (Liquid Glass):** solo en controles que flotan sobre el mapa. Nunca en el contenido ([Materials](https://developer.apple.com/design/human-interface-guidelines/materials)).
- **Íconos:** SF Symbols, de un solo color. Los únicos con color propio son tus lugares: ese color lo eliges tú.
- **Movimiento:** uno solo es protagonista, el amanecer. El boleto es su cierre: sale en menos de un segundo, cuando el camión ya frenó, sin confeti. Se recuerda el final del viaje, y aquí el final es un recuerdo tuyo, no un premio. Con "Reducir movimiento", fundidos.
- **Sonido:** además de la alarma, solo la llegada: una campanita y, con cada tirón del boleto, la maquinita que lo imprime. Antes el boleto salía callado; el sonido lo vuelve de papel y dura lo mismo que el movimiento, sin alargar nada. Nunca suena con el teléfono en silencio, en un viaje con alarma silenciosa ni con "Reducir movimiento".
- **Háptica:** leve al tocar, selección al elegir, éxito al llegar. Callada durante el viaje ([Playing haptics](https://developer.apple.com/design/human-interface-guidelines/playing-haptics)).

## 6. Palabras

- **Corto y claro, sin explicar de más.** Un título de 2 a 4 palabras y, si hace falta, un renglón con un dato: lugar, hora o número. Si una frase explica cómo funciona algo, se quita.
- Los datos se separan con "·": "TAME 68 · 4 min a pie", "Cada 16 min · Horario 3:44 p.m.". "Horario" dice que es el programado, no dónde viene el camión.
- Español de Mérida, de tú: camión, parada, "¿A dónde vas?".
- También en inglés, según el idioma del iPhone; no hay selector propio. Se traduce la intención, no palabra por palabra: "¿A dónde vas?" es "Where are you going?". Los nombres de rutas, paradas y lugares no se traducen. Todo texto nuevo va en `Shared/Localizable.xcstrings` con su inglés.
- Los botones empiezan con verbo: "Iniciar viaje", "Guardar".
- La alarma se apaga con "Ya desperté": lo que diría la persona, no la instrucción. Las flechas dicen que se desliza, y tocarlo mueve la perilla para enseñarlo.
- Se dice lo que pasa, no cómo funciona: "Te despierto 2 paradas antes", no "radio de geocerca".
- **No se dice "duerme" si todavía no te subes.** Primero camina, luego espera tu ruta, luego duerme.
- A pie vas despierto: "Te aviso" y "Llegas", no "Te despierto" ni "Bajas".
- Lo calculado se marca: "unos 32 min", "≈ 4 paradas".

## 7. Qué se aprende de otras apps

| App | Qué hace bien | Qué tomamos |
|---|---|---|
| [Transit 6.0](https://help.transitapp.com/article/546-transit-6-0-quick-start-guide) | Agrandó las salidas porque eran difíciles de leer | Una cifra enorme por pantalla |
| [Transit GO](https://help.transitapp.com/article/549-how-to-use-go) | Cuenta 5, 4, 3… paradas y solo despierta el teléfono cuando toca actuar | Se cuenta en paradas, no en kilómetros |
| [Citymapper GO](https://content.citymapper.com/news/517/go-your-personal-trip-assistant) | Un botón en cualquier ruta activa el aviso de bajada | Iniciar siempre está en el mismo lugar |
| Mapas de Apple | Casa y Trabajo listos para agregar; pasos del viaje en orden | "Agregar Casa" y el recorrido por pasos |
| Reloj de Apple | Una lista, un interruptor, cero explicación | La lista de lugares se edita y se borra igual |

Mobbin pide un plan de paga, así que estas referencias salen de las páginas públicas y de las apps de Apple, no de su catálogo.

## 8. Que se vuelva hábito, sin trucos

"Adictiva" aquí es un hábito que la persona aprobaría si se lo explicaras.

| Paso | En BusNap |
|---|---|
| **Disparador** | A tu hora de siempre, Inicio pregunta "¿Vas a Casa?"; widget y Siri |
| **Acción** | Un toque |
| **Recompensa** | Despertar a tiempo, tu boleto con cuánto viajaste tranquilo y "Tu semana" |
| **Inversión** | Tus lugares, la estrella de "Vas seguido" y el aviso que la app aprende de "¿Te desperté a tiempo?" |

Con qué se sostiene:

- Bajar el esfuerzo funciona mejor que motivar (Fogg, 2009).
- Más grande y más cerca es más rápido de tocar (Fitts, 1954); casi la mitad de la gente usa el teléfono con una mano (Hoober, 2013).
- Menos opciones, decisión más rápida (Hick, 1952).
- Se recuerda el momento más intenso y el final (Kahneman y otros, 1993): por eso se cuidan la alarma y la llegada.
- Un vistazo de 2 segundos (criterio de NHTSA para conductores; aquí es una analogía).
- Quien ve información de llegada siente la espera más corta ([Watkins y otros, 2011](https://ideas.repec.org/a/eee/transa/v45y2011i8p839-848.html)). Es con tiempo real, que BusNap no tiene.

**No se hace:** rachas que se rompen, notificaciones para que vuelvas, cifras inventadas, esperas falsas, culpa, ni celebrar mientras suena la alarma.

## 9. Lista antes de dar por bueno un cambio

- [ ] ¿Se entiende en 2 segundos? ¿Qué recuerda alguien que la vio un instante?
- [ ] ¿Hay un solo botón principal y una sola cifra o frase protagonista?
- [ ] ¿Se puede quitar algo sin perder nada?
- [ ] ¿Existe un componente del sistema para esto?
- [ ] ¿El amarillo solo habla de la alarma?
- [ ] ¿Se alcanza con el pulgar y mide 44 pt o más?
- [ ] ¿Funciona en claro, en oscuro y con letra muy grande? ¿Algún título se corta?
- [ ] ¿VoiceOver lo lee con sentido?
- [ ] ¿Con el teclado arriba se ve lo que escribes?
- [ ] ¿Se puede deshacer?
- [ ] ¿La alarma sigue igual de fiable? (pruebas en verde)
- [ ] ¿Hay capturas en `Design/capturas/<fecha> <tema>/`?
