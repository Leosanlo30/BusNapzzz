# BusNap: plan de mejoras Hook

Plan elaborado con el skill `hook-design` (`~/hackathon/Agent/skills/hook-design`). Cada recomendación cita su fuente en `references/evidencia.md` de ese skill. Fecha: 23 dic 2026. Rama: `render-ligero-y-paradas`.

Adaptado con dos documentos de referencia: un recorrido por 50 apps y el plan de flujo del viaje (`~/Documents/BusNap-referencias/`). Los ingresos quedan fuera de este plan hasta que se decida revisarlos.

## 1. Punto de partida

**Trabajo central:** despertar a la persona antes de su parada para que pueda dormir o distraerse en el camión sin vigilar la ventana.

**Momento crítico:** la alarma. Tiene que sonar a tiempo, con la pantalla bloqueada, sin GPS perfecto y sin internet. Ninguna mejora de este plan puede hacerla menos fiable, más tardía o más ruidosa antes de tiempo.

**Contexto de uso:** Mérida, transporte público. La persona va sentada o de pie, con una mano en el tubo, con sueño, sol o vibración del camión. Abre la app con prisa justo al subir y la vuelve a mirar medio dormida. Emoción de llegada: un poco de ansiedad ("¿y si me paso?"). Emoción buscada: confianza ("puedo cerrar los ojos").

**Los siete momentos del viaje:** primera vez → elegir parada → preparar aviso → viajar → pantalla bloqueada → despertar → llegar. Hoy faltan tres: la primera vez (no hay bienvenida ni prueba de alarma), la pantalla bloqueada (el teléfono no dice nada) y la llegada (la app vuelve al mapa). Cada mejora se ubica en uno de ellos.

**Dispositivos:** mínimo iOS 17 (hoy 26.2). Así funciona en todo iPhone 11, tenga la versión que tenga, y también en XS y XR. Bajar más obligaría a reescribir la app: `@Observable` y el `Map` de SwiftUI piden iOS 17. Lo que solo existe en versiones nuevas (el vidrio de iOS 26, AlarmKit, la sacudida `.wiggle` de iOS 18) se usa si el sistema lo tiene, con un sustituto en iOS 17–25. La alarma nunca depende de esas funciones.

**Datos:** solo paraderos de OpenStreetMap (`paradas_merida.json`, licencia ODbL), con las rutas que pasan por cada uno. El archivo de rutas de origen desconocido (`RUTAS_Merida_2.geojson`) se borra del repo y sale de los pendientes legales.

**Rutas medidas** (código actual):

| Ruta | Pasos | Toques | Decisiones |
|---|---|---|---|
| En frío (usuario nuevo) | abrir → permiso "Al usar" → buscar o tocar mapa → configurar → Iniciar → permiso "Siempre" → permiso de notificaciones | 5–7 + teclado | 3 (destino, modo, aviso) |
| En caliente (con favoritos) | abrir → tocar favorito → pantalla de configuración → Iniciar | 2 | 0–2 (revisa modo y aviso) |
| Sin abrir la app | no existe | — | — |

## 2. Auditoría: 29/56

```
1 Fitts 7/8 · 2 Distracción 5/8 · 3 Simplicidad 4/8 · 4 Feedback 4/8
5 Emoción 3/8 · 6 Social 2/8 · 7 Progreso 4/8
```

### Lo que ya funciona (no tocar)

- **Pantalla del viaje:** una cifra protagonista de 96 pt, una frase ("Todo va bien, duerme") y "Terminar viaje" de 56 pt a todo el ancho abajo, con deshacer (`TripView.swift:131-203`, `MapDashboardViewModel.swift:591`). Pasa la prueba de los 2 segundos.
- **Alarma:** una sola instrucción de 44 pt y "Desliza: ya me bajé" de 78 pt, que evita apagarla medio dormido (`TripView.swift:95-129`, `TripView.swift:320-369`).
- **Paleta "Noche segura":** cada color tiene un solo trabajo (noche = descanso, luna = ruta, verde = todo bien, amanecer = despertar) y el contraste está verificado (`Palette.swift`). Es la base emocional de todo el plan.
- **Voz:** "Te despierto unos 5 min antes de…, aunque la pantalla esté bloqueada" (`TripView.swift:224-228`). Cálida y concreta.
- **Permisos en contexto:** "Siempre" y notificaciones se piden al iniciar el primer viaje (`MapDashboardViewModel.swift:509-561`).
- **Retomar:** el viaje sobrevive a que iOS cierre la app (`ActiveTripStore`) y hay recientes.
- **Objetivos táctiles:** botones de 56 pt (`AppConstants.swift:31`), controles circulares de 44 pt (`AppThemeModifier.swift:13`).

### Brechas principales

1. **El viaje termina en silencio.** Tras deslizar "ya me bajé", `dismissFinished()` solo llama a `cancelTrip()` (`MapDashboardViewModel.swift:585-587`) y la app vuelve a la búsqueda. El final del viaje, el momento que más pesa en el recuerdo, no existe. Si el usuario termina a mano, ve "Viaje terminado · Alarma apagada" (`BottomSheetContent.swift:529-531`).
2. **No hay ruta sin abrir la app:** ni Live Activity, ni widget, ni atajos, ni Siri. El proyecto tiene solo el target de la app (`project.pbxproj:131`). Con el teléfono bloqueado, el usuario no ve nada hasta la alarma.
3. **No hay onboarding.** La app pide "Al usar" en cuanto aparece (`MapDashboardViewModel.swift:287-291`), antes de explicar nada. La prueba de alarma, el momento que genera confianza, está escondida en Ajustes.
4. **No hay progreso entre viajes ni inversión.** Solo 8 recientes. El aviso es global: la app no aprende que a "Casa" conviene avisar antes.
5. **No hay señales sociales** (ni reseñas pedidas en el momento adecuado).

### Ciclo Hook actual

| Paso | Hoy | Falta |
|---|---|---|
| Disparador | Interno: subir al camión con sueño. Externo: ninguno. | Live Activity, atajos, sugerencias de Siri a la hora habitual |
| Acción | 2 toques desde un favorito, con una pantalla de revisión en medio | Iniciar a un toque; iniciar sin abrir la app |
| Recompensa | Despertar a tiempo (la del trabajo central) | Que se note: una llegada celebrada y un dato del viaje |
| Inversión | Favoritos y recientes | Aviso aprendido por destino, historial, lista de "tus viajes" |

## 3. Mejoras

### Fase 1 · Ganancias rápidas

Las dos primeras tocan el momento crítico, así que van primero y se prueban en un iPhone real antes de cualquier otra cosa. La fase 1 termina cuando haya 20 viajes reales con 20 alarmas a tiempo y al menos 5 personas usando la app.

### B16. Alarma normal o silenciosa
- Principio(s): 2 Distracción, 3 Simplicidad, 5 Diseño emocional · Paso del ciclo: acción + inversión
- Hoy: la alarma siempre suena; la vibración es un interruptor aparte en Ajustes (`SettingsView.swift:59`). `playAlarm` reproduce el tono siempre y vibra si está activado (`AudioManager.swift:63-82`), y la notificación lleva sonido siempre (`NotificationManager.swift:50`). No se puede pedir "solo vibra" para un viaje.
- Propuesta: un selector de dos opciones junto a "Avisarme antes de llegar", con icono y texto:
  - **Normal:** sonido + vibración, como hoy.
  - **Silenciosa:** solo vibración. Para el teléfono bloqueado en el bolsillo sin hacer ruido.
  En modo silencioso, la vibración usa un patrón propio y fuerte (ráfagas largas, casi continuas: `VibrationPattern.alarm`), la notificación sale sin sonido pero con nivel "Time Sensitive" y la Live Activity (B8) se pone color amanecer. Una opción, **activada por defecto**: "Si no respondo en 1 min, que suene" (como Alarmy: si no haces nada, la app te protege). No hay "posponer". El modo se recuerda en general y por favorito, y se ve en la fila ("Camión · 5 min · Silenciosa").
- Por qué funciona: el usuario elige cómo lo despiertan según dónde está, sin entrar a Ajustes (Fogg 2009: capacidad). Háptica con un patrón propio, inconfundible (Apple HIG, Playing haptics). Recordarlo es inversión (Eyal 2014).
- Métrica: % de viajes en modo silencioso; % "Justo a tiempo" en silencioso frente a normal → como mucho 5 puntos por debajo.
- Esfuerzo: S–M · Riesgo / ética: dormido, con el teléfono en el bolsillo, una vibración puede no sentirse. Por eso el patrón fuerte y la opción de que suene si no hay respuesta. **Prueba técnica previa:** confirmar en dispositivo que el bucle de vibración (`AudioManager.swift:166-175`) sigue funcionando con la pantalla bloqueada y sin audio sonando. Si iOS lo corta, evaluar AlarmKit (solo en iOS 26; en iOS 17–25 queda la sesión de audio) o mantener la sesión de audio activa mientras vibra, revisando las normas de App Review.

### B17. Si estás usando el teléfono: "Pide tu parada"
- Principio(s): 4 Feedback emocional (inteligente), 2 Distracción · Paso del ciclo: disparador
- Hoy: la alarma es igual si duermes o si estás despierto en otra app: suena a pantalla completa y llega la notificación (`TripEngine.swift:174`). Si estás despierto viendo otra app, es demasiado.
- Propuesta: al llegar a la zona de alarma, la app distingue tres situaciones:
  1. **BusNap abierta:** la pantalla de amanecer, como hoy.
  2. **Teléfono desbloqueado, en otra app** (BusNap en segundo plano y datos protegidos disponibles): un banner "Time Sensitive", **"Pide tu parada · Bajas en la siguiente: Walmart Paseo de Montejo"**, con una vibración doble corta y sin alarma larga. Acciones: "Ya la pedí" (apaga la alarma) y "Abrir". Si no hay respuesta en 30 s, salta la alarma completa según el modo.
  3. **Pantalla bloqueada o en el bolsillo:** la alarma completa según el modo (B16).
  En los tres casos, la Live Activity y la Dynamic Island se vuelven color amanecer con "Pide tu parada".
- Por qué funciona: la app responde al contexto del usuario y eso se siente inteligente; el feedback es proporcional a la situación (Apple HIG, Feedback). Un banner se entiende en un vistazo de 2 s sin sacar al usuario de lo que hace.
- Métrica: % de avisos atendidos en ≤ 30 s en la situación 2 → ≥ 80 %; ninguna llegada tarde causada por el banner.
- Esfuerzo: M · Riesgo / ética: detectar mal la situación. La regla es a prueba de fallos: **ante cualquier duda, alarma completa**, nunca silencio. "Datos protegidos disponibles" solo indica desbloqueo si el teléfono tiene código; si no lo tiene, se trata como bloqueado.

### B1. La llegada que se celebra
- Principio(s): 5 Diseño emocional, 4 Feedback emocional · Paso del ciclo: recompensa
- Hoy: tras deslizar, la app vuelve a la búsqueda sin decir nada (`MapDashboardViewModel.swift:585-587`). El final manual dice "Alarma apagada" (`BottomSheetContent.swift:531`).
- Propuesta: al deslizar, el degradado de amanecer se aclara a "día" en 0.6 s y aparece una tarjeta: **"Llegaste a Walmart Paseo de Montejo"**, y debajo, "Viajaste 23 min sin vigilar tu parada". Háptica `.success` (ya existe) y un sonido corto de llegada, de la misma familia que la alarma, que respeta el interruptor de silencio. Botón "Listo" de 56 pt; si no se toca, la tarjeta se va sola a los 6 s. El texto del final manual pasa de "Alarma apagada" a "Viaje terminado. Aquí estaré para el siguiente." Después de deslizar, la app ya no vuelve directo al mapa: primero va la tarjeta.
- Por qué funciona: regla pico-final (Kahneman et al. 1993): el final domina el recuerdo de la experiencia. Recompensa verbal e informativa, que refuerza la motivación intrínseca (Deci, Koestner & Ryan 1999). El "high five" de Mailchimp: convertir el alivio de terminar en un momento (Walter 2011).
- Métrica: % de viajes con llegada que muestran la tarjeta → 100 %; valoración del momento en prueba con 5 usuarios ("¿cómo te sentiste al llegar?").
- Esfuerzo: S · Riesgo / ética: la persona se está bajando del camión. La tarjeta aparece solo después de deslizar, nunca bloquea y se cierra sola. Sin sonido si el teléfono está en silencio.

### B2. "¿Te desperté a tiempo?"
- Principio(s): 4 Feedback emocional (inteligente), 3 Simplicidad · Paso del ciclo: inversión
- Hoy: el aviso (3, 5 o N min) es global (`LeadTimePickerView.swift`). La app no sabe si despertó bien ni aprende.
- Propuesta: dentro de la tarjeta de llegada, tres botones grandes en una fila: **"Muy pronto" · "Justo a tiempo" · "Muy tarde"**. Si responde "Muy tarde", la app contesta en la misma tarjeta: "Entendido. La próxima vez que vayas a Casa te aviso 1 min antes." El ajuste se guarda por favorito y se ve en su fila ("6 min antes").
- Por qué funciona: inversión que mejora el siguiente ciclo (Eyal 2014). La app "aprende y lo dice": mostrar trabajo real aumenta el valor percibido (Buell & Norton 2011).
- Métrica: % de respuestas → ≥ 40 %; % "Justo a tiempo" → ≥ 85 % a los 30 días.
- Esfuerzo: S–M (campo opcional en `Destination`, decodificación compatible) · Riesgo / ética: preguntar en cada viaje es insistencia (Gray et al. 2018). Se pregunta en los 3 primeros viajes a cada destino y después 1 de cada 5; si el usuario lo ignora 2 veces seguidas, deja de preguntar.

### B3. Feedback proporcional y silencio durante el descanso
- Principio(s): 4 Feedback emocional · Paso del ciclo: acción → recompensa
- Hoy: hay háptica en las filas (`.hapticLight`) y al deslizar (`TripView.swift:363`). "Iniciar viaje" no responde con háptica (`PrimaryButton.swift:15`). Solo `VehicleMarker` respeta "Reducir movimiento" (`VehicleMarker.swift:29`).
- Propuesta, con una regla: **feedback mientras el usuario está despierto; silencio total mientras descansa, salvo la alarma.**
  | Evento | Respuesta |
  |---|---|
  | Iniciar viaje | Háptica `.start` + transición "Cae la noche" (B4) |
  | GPS fijado ("Siguiéndote") en los primeros segundos | Háptica `.selection` leve, solo si la pantalla está encendida |
  | Durante el viaje | Nada: ni háptica, ni sonido, ni notificaciones |
  | Alarma | La de hoy, sin cambios |
  | Llegada | `.success` + sonido corto (B1) |
  Todas las animaciones nuevas comprueban `accessibilityReduceMotion` y usan un fundido si está activo.
- Por qué funciona: respuesta < 0.1 s que se siente causada por el usuario (Nielsen); feedback proporcional y moderado (Apple HIG, Playing haptics).
- Métrica: 100 % de acciones principales con respuesta háptica o visual < 0.1 s; 0 eventos de feedback entre el inicio y la alarma.
- Esfuerzo: S · Riesgo / ética: un aviso a media siesta despertaría antes de tiempo; por eso la regla del silencio.

### B4. "Cae la noche": el inicio del viaje como momento
- Principio(s): 5 Diseño emocional · Paso del ciclo: acción → recompensa inmediata
- Hoy: al iniciar, la hoja se cambia por `TripView` con un resorte genérico (`MapDashboardViewModel.swift:537`). No hay un momento que diga "ya puedes descansar".
- Propuesta: animación de 0.8 s: el mapa se oscurece hacia `night` (#0B1530), la luna del ícono sube desde abajo, el arco se dibuja de izquierda a derecha y aparece "Todo va bien, duerme". Háptica `.start` al empezar. Con "Reducir movimiento": fundido de 0.3 s.
- Por qué funciona: una emoción ancla por momento y cada color con un solo trabajo (Norman 2004, nivel visceral; Elliot & Maier 2014 sobre significado aprendido del color). Empezar por un solo momento con personalidad (Walter 2011).
- Métrica: prueba con 5 usuarios: ≥ 4 describen el inicio con palabras de calma o confianza.
- Esfuerzo: S–M · Riesgo / ética: no debe retrasar el inicio del GPS; la animación corre en paralelo a `startTracking`.

### B5. Iniciar a un toque desde "Mis viajes"
- Principio(s): 1 Fitts, 2 Distracción, 3 Simplicidad · Paso del ciclo: acción
- Hoy: tocar un favorito abre la configuración (`BottomSheetContent.swift:169`, `MapDashboardViewModel.swift:444`) y hay que tocar "Iniciar viaje" (`BottomSheetContent.swift:277`) tras revisar modo, aviso y nombre. Son 2 toques con una pantalla de decisiones en medio, de pie en un camión.
- Propuesta: cada fila de "Mis viajes" muestra debajo del nombre lo que pasará ("Camión · 5 min antes") y a la derecha una cápsula **"Iniciar"** de 56 × 44 pt. Tocar la cápsula inicia el viaje con los valores recordados. Tocar el resto de la fila abre la configuración como hoy. Al iniciar así aparece "Viaje a Casa iniciado · Deshacer" durante 5 s, reutilizando `UndoToast`.
  - **Viaje habitual:** si un destino se repite (3 viajes en 2 semanas), su fila es más grande y va primero, con un solo botón dominante, como el botón único de Shazam. Es "repetir el viaje de ayer" (Starbucks).
  - **Búsqueda:** si se escribe un número, primero van las paradas de esa ruta, y el texto que coincide se resalta.
  - Sin los colores oficiales de Va y Ven (`LEGAL.md` §3).
- Por qué funciona: Fitts (1954), la acción a la distancia del pulgar; "la cercanía gana a la perfección": un inicio inmediato con valores recordados vale más que revisar todo. Fogg (2009): subir la capacidad antes que la motivación. Hick-Hyman: cero decisiones en la ruta caliente.
- Métrica: segundos de abrir la app a viaje activo desde un favorito → ≤ 3 s; % de viajes iniciados desde la cápsula → ≥ 50 %.
- Esfuerzo: S · Riesgo / ética: inicio accidental por un frenón. Lo cubren la háptica de inicio, el deshacer y la pantalla del viaje, que es inconfundible.

### B6. Primera vez: la promesa y la prueba
- Principio(s): 5 Diseño emocional, 3 Simplicidad, 7 Progreso · Paso del ciclo: disparador → acción
- Hoy: no hay onboarding. "Al usar" se pide al aparecer la pantalla (`MapDashboardViewModel.swift:287-291`). El estado vacío es un texto (`BottomSheetContent.swift:238-250`). La prueba de alarma está en Ajustes.
- Propuesta: tres pantallas con la paleta de noche, con "Saltar" siempre visible y que no vuelven a salir:
  1. **"Duerme. Yo te despierto."** La luna sobre la noche y debajo "Sin registro. Todo se queda en tu teléfono." Botón "Empezar".
  2. **"Así te despierto"**. Primero una pregunta: "¿Te duermes o te distraes?". "Me duermo" elige Normal y "Me distraigo" elige Silenciosa (B16), como Calm, que elige el tipo de aviso con una pregunta. Después suena la alarma suave en ese modo y vibra; la pantalla se vuelve amanecer; el usuario desliza "ya me bajé" con el mismo `SlideToStop`. Es su primera llegada: aparece la tarjeta de B1 en versión corta ("Así se siente llegar").
  3. **"¿Dónde te bajas casi siempre?"** Buscar o tocar el mapa para guardar Casa. Aquí se pide "Al usar", con el motivo a la vista ("para ver dónde estás en el mapa"). Al guardar, la lista de B9 empieza en "1 de 3".
  El permiso "Siempre" se sigue pidiendo al iniciar el primer viaje, pero antes del diálogo de iOS se ve un ejemplo (como Opal): "Con el teléfono bloqueado en tu bolsa, iOS solo me deja despertarte si puedo ver tu ubicación siempre. No sale de tu iPhone."
- Por qué funciona: la gente quiere empezar ya y aprende haciendo (Apple HIG, Onboarding y Launching). Primero valor, después registro y permisos (Wroblewski 2008). La emoción empieza en el onboarding. Casa guardada = progreso dotado con una razón real (Nunes & Drèze 2006).
- Métrica: % de usuarios nuevos que inician un viaje en 24 h → ≥ 50 %; % que guarda un favorito en la primera sesión → ≥ 60 %.
- Esfuerzo: M · Riesgo / ética: un onboarding que estorba. Máximo 3 pantallas, "Saltar" en todas, el sonido de la prueba respeta el volumen.

### B7. Reseña en el pico
- Principio(s): 6 Prueba social · Paso del ciclo: recompensa (tribu)
- Hoy: no se piden reseñas.
- Propuesta: llamar a `requestReview` (entorno de SwiftUI) cuando se cierra la tarjeta de llegada del tercer viaje marcado "Justo a tiempo". Nunca desde un botón, nunca tras "Muy tarde" o una cancelación. Como mucho una vez por versión.
- Por qué funciona: para quien busca BusNap en la App Store, la prueba social real son las reseñas. Apple recomienda el aviso del sistema y pedirlo tras una experiencia completa y buena (Apple HIG, Ratings and reviews).
- Métrica: valoración media → ≥ 4.6; número de reseñas por cada 100 usuarios activos.
- Esfuerzo: S · Riesgo / ética: ninguno si se respetan las reglas de Apple (máximo 3 veces al año, el sistema decide).

### Fase 2 · Núcleo

### B8. Live Activity y Dynamic Island
- Principio(s): 2 Distracción, 7 Progreso · Paso del ciclo: disparador + recompensa
- Hoy: no hay target de widget ni ActivityKit (`project.pbxproj:131`). Con el teléfono bloqueado no se ve nada hasta la alarma.
- Propuesta:
  - **Pantalla de bloqueo:** la hora primero y en grande, "Te despierto 6:46" (como Flighty y Uber), y debajo la luna, el nombre de la parada y la tira bus → campana → bandera (la misma de `TripStrip`).
  - **Dynamic Island compacta:** luna a la izquierda y "2.2 km" a la derecha. **Expandida:** la tira y "Terminar viaje".
  - **Alarma:** la actividad se vuelve color amanecer con "Bájate en la siguiente".
  - **Llegada:** "Llegaste ✓" durante 2 min y se cierra.
  Se actualiza solo cuando cambia el tramo de distancia (cada 100 m o 30 s, lo que ocurra después), desde las mismas actualizaciones de ubicación que ya recibe la app en segundo plano.
- Por qué funciona: Apple HIG recomienda Live Activities para tareas con inicio y fin claros de hasta 8 h; esta es la tarea ideal. Un vistazo de 2 s sin desbloquear (criterio NHTSA como analogía). Ver el progreso sin abrir la app quita la ansiedad que impide cerrar los ojos.
- Métrica: % de viajes con Live Activity → ≥ 90 %; aperturas de la app durante el viaje (indicador de ansiedad) → bajan ≥ 30 % sin que baje la tasa de llegada.
- Esfuerzo: M–L (extensión de widget, `ActivityAttributes`, App Group) · Riesgo / ética: batería y límites de actualización. Se actualiza por tramos y nunca cambia la lógica de la alarma; si la Live Activity falla, la alarma sigue igual.

### B9. "Tus viajes de siempre": 1 de 3
- Principio(s): 7 Progreso visible · Paso del ciclo: inversión
- Hoy: los favoritos se guardan desde un menú de estrella con 7 categorías (`BottomSheetContent.swift:392-419`). No hay invitación ni progreso.
- Propuesta: mientras haya menos de 3 favoritos, una fila compacta bajo "Mis viajes": anillo y "Casa ✓ · Trabajo · Escuela — 1 de 3". Tocar un espacio vacío abre la búsqueda con esa etiqueta preparada. Al completar 3: "Listo: tus viajes de siempre, a un toque" con háptica `.success`, y la fila desaparece para siempre. Se puede ocultar.
- Por qué funciona: progreso dotado con razón real (Casa ya guardada en B6; Nunes & Drèze 2006); umbral cercano (Kivetz et al. 2006); retomar lo inconcluso (Ovsiankina, meta-análisis de Ghibellini & Meier 2025). Los favoritos son la inversión que hace más rápido el siguiente viaje (B5).
- Métrica: % de usuarios con ≥ 2 favoritos el día 7 → ≥ 50 %.
- Esfuerzo: S · Riesgo / ética: sin insignias rojas ni mensajes de culpa; se oculta con un toque.

### B10. Minutos tranquilos
- Principio(s): 7 Progreso, 4 Feedback · Paso del ciclo: recompensa (uno mismo)
- Hoy: no hay historial (solo 8 recientes, `MapDashboardViewModel.swift:232`).
- Propuesta: un registro local de viajes (fecha, destino, minutos, respuesta de B2). Un total que **solo crece**: "Llevas 4 h 12 min de viaje sin vigilar tu parada". El siguiente hito siempre a la vista: "Te faltan 48 min para 5 horas". Hitos: 1 h, 5 h, 10 h, 24 h ("un día entero"), 50 h, 100 h. Al cruzar uno, la tarjeta de llegada lo dice en una línea extra. Se ve en Ajustes ("Tus viajes") y en la tarjeta de llegada. Sin rachas, sin contadores que vuelvan a cero.
- Por qué funciona: gradiente de meta con umbral cercano (Kivetz et al. 2006); recompensa informativa (Deci et al. 1999). El nombre es honesto: no afirma que durmió, sino que no tuvo que vigilar.
- Métrica: % de usuarios que alcanzan 1 h → seguimiento; retención D28 de quienes vieron un hito frente a quienes no (observacional).
- Esfuerzo: S–M (registro en `UserDefaults` o SwiftData) · Riesgo / ética: puerta ética 5: viajar depende de la vida del usuario, por eso nada se rompe ni se pierde.

### B11. Paradas que faltan
- Principio(s): 7 Progreso, 2 Distracción · Paso del ciclo: recompensa (caza)
- Hoy: el arco cuenta kilómetros (`TripView.swift:212-217`). Es exacto, pero en el camión se piensa en paradas. `paradas_merida.json` tiene las paradas y la ruta ya se dibuja en `TripBackdrop`.
- Propuesta: bajo la cifra grande, "≈ 6 paradas" que baja con `numericText`, y marcas pequeñas en la tira por cada parada. Se cuentan las paradas a menos de 25 m de la línea de ruta entre la posición actual y el destino. Se oculta si no hay datos de paradas o si la ruta es poco fiable.
- Por qué funciona: umbrales cercanos en la unidad mental del usuario (Kivetz et al. 2006). Para quien va despierto, contar paradas es más tranquilizador que contar metros.
- Métrica: comprensión en prueba de 2 s (≥ 4 de 5 dicen cuánto falta); % de viajes en Mérida con conteo visible.
- Esfuerzo: M · Riesgo / ética: la geometría de MapKit en modo camión es la de un coche, no la de la ruta real, así que el conteo puede fallar. Siempre con "≈", nunca afecta a la alarma, y se oculta si la confianza es baja.

### B12. Atajos, Siri y Centro de Control
- Principio(s): 3 Simplicidad, 2 Distracción · Paso del ciclo: disparador + acción
- Hoy: no hay App Intents.
- Propuesta: `AppShortcutsProvider` con "Despiértame en Casa con BusNap" (un atajo por favorito); control del Centro de Control y del botón de acción "BusNap: Casa"; widget circular de pantalla de bloqueo con la luna. Se dona el intent al iniciar cada viaje para que iOS lo sugiera a la hora habitual en Spotlight y en la pantalla de bloqueo.
- Por qué funciona: el disparador llega en el momento en que ya existe la motivación (Fogg 2009) y lo pone el sistema, no una notificación nuestra. Es la ruta sin abrir la app.
- Métrica: % de viajes iniciados desde atajo, control o widget → ≥ 20 % a los 60 días.
- Esfuerzo: M · Riesgo / ética: bajo. Si falta el permiso "Siempre", el intent abre la app y lo explica.

### B13. Sugerencia según la hora
- Principio(s): 4 Feedback emocional (anticipar), 3 Simplicidad · Paso del ciclo: disparador → acción
- Hoy: la hoja siempre empieza igual.
- Propuesta: si el registro de B10 muestra un patrón (el mismo destino ±45 min, 3 veces en 2 semanas), la primera fila de la hoja dice "6:40 p.m. · ¿Vas a Casa?" con la cápsula "Iniciar" de B5. Todo se calcula en el teléfono.
  A la hora habitual, Casa o Trabajo sube al primer lugar de "Mis viajes" (YouTube ordena según la hora).
- Por qué funciona: una respuesta que anticipa se siente inteligente; cero decisiones en la ruta caliente (Hick-Hyman).
- Métrica: % de sugerencias aceptadas → ≥ 40 %.
- Esfuerzo: S–M · Riesgo / ética: dentro de la app siempre. Fuera de ella, solo si el usuario lo activa (apagado por defecto): un aviso al día como máximo, a su hora habitual de viaje (BeReal).

### B14. Tarjeta para compartir
- Principio(s): 6 Prueba social, 5 Diseño emocional · Paso del ciclo: recompensa (tribu) → disparador externo para otros
- Hoy: nada.
- Propuesta: en la tarjeta de un hito (B10), un botón secundario "Compartir" genera una imagen: degradado noche → amanecer, la luna y "5 horas de viaje sin vigilar mi parada · BusNap". Sin ubicación ni nombre de parada por defecto. `ShareLink`.
- Por qué funciona: mostrar, no decir; lo que se comparte es un logro real del usuario, no un anuncio.
- Métrica: compartidos por cada 100 hitos; instalaciones desde el enlace de campaña de App Store.
- Esfuerzo: S–M · Riesgo / ética: privacidad, por eso sin ubicación por defecto.

### B18. "Te pasaste": segundo aviso
- Principio(s): 4 Feedback emocional (inteligente), 2 Distracción · Paso del ciclo: disparador
- Hoy: cuando suena la alarma, el GPS se detiene (`MapDashboardViewModel.swift:710-714`). Si la persona desliza medio dormida y no se baja, nadie se entera.
- Propuesta: después de deslizar, la ubicación se sigue 3 min más. Si la persona se aleja más de 300 m de la parada a velocidad de camión (más de 15 km/h), suena la alarma completa: **"Te pasaste de Walmart Paseo de Montejo. Bájate en la siguiente."** Es lo que hace Google Maps cuando te sales de la ruta.
- Por qué funciona: la red de seguridad es lo que da confianza para cerrar los ojos; ante la duda, la app avisa.
- Métrica: segundos avisos por cada 100 viajes (seguimiento); viajes que terminan lejos de la parada sin segundo aviso → 0.
- Esfuerzo: M · Riesgo / ética: falsas alarmas si la persona se sube a un taxi al bajar. Por eso solo cuenta un alejamiento sostenido durante 3 min y nunca suena más de una vez. El GPS extra dura 3 min, nada más.

### B19. Red de seguridad: algo suena aunque falle el GPS
- Principio(s): 4 Feedback emocional, 2 Distracción · Paso del ciclo: disparador
- Hoy: la alarma depende de la geocerca y del umbral de 100 m (`TripEngine.swift:15-27`). Si el GPS falla, no suena nada y la app no lo dice.
- Propuesta:
  - **Límite por tiempo** (como Sleep Cycle, que siempre suena a una hora final): al iniciar, la app programa una notificación de respaldo para la hora estimada de llegada más un 50 % (mínimo 10 min). Si la alarma normal suena antes, el respaldo se cancela.
  - **GPS perdido:** si en 2 min no llega ninguna ubicación útil, la app lo dice con lo que pasó y qué hacer (como Nu): "Perdí el GPS. Fíjate en tu parada."
  - Hecho así: el plazo de 2 min cuenta desde el inicio del viaje o desde un error de ubicación de iOS, nunca entre dos lecturas (con el camión parado, el filtro de distancia deja pasar minutos sin lecturas y eso no es perder el GPS). El titular cambia a "Perdí el GPS" con la hora del respaldo; con la app cerrada llega una notificación sin sonido.
- Por qué funciona: el fallo se vuelve visible y siempre hay un último aviso, así la confianza no depende de que todo salga bien.
- Métrica: viajes sin ninguna alarma → 0; avisos de GPS perdido por cada 100 viajes.
- Esfuerzo: S–M · Riesgo / ética: el respaldo puede sonar tarde si el tráfico es peor que la estimación. Es un último recurso y su texto lo dice: "No pude confirmar tu parada. Revisa dónde vas."

### B20. "Llego 6:51": avisar a alguien
- Principio(s): 6 Prueba social · Paso del ciclo: recompensa (tribu) → disparador externo para otros
- Hoy: nada.
- Propuesta: en la pantalla del viaje, un botón secundario "Avisar que llego" abre `ShareLink` con "Voy en camino. Llego a Walmart Paseo de Montejo cerca de las 6:51." La persona elige a quién por WhatsApp o Mensajes (como DiDi). Sin ubicación en vivo, sin cuenta y sin red propia.
- Por qué funciona: mostrar, no decir; quien recibe el mensaje ve la app en uso real.
- Métrica: % de viajes con aviso enviado.
- Esfuerzo: S · Riesgo / ética: privacidad. Solo hora y nombre de la parada, y solo cuando la persona lo envía.

### B21. Widget "Avísame en Casa"
- Principio(s): 3 Simplicidad, 1 Fitts · Paso del ciclo: disparador + acción
- Hoy: no hay widget (`project.pbxproj:131`).
- Propuesta: un widget de inicio con 1 a 3 viajes guardados. Tocar "Casa" inicia el viaje con un `AppIntent` (widgets interactivos, desde iOS 17). Durante el viaje, el widget muestra la hora de la alarma. Una guía de 2 pasos para añadirlo, mostrada una sola vez después del tercer viaje (como Waterllama y Locket).
- Por qué funciona: el disparador queda en la pantalla de inicio y la acción cuesta un toque (Fogg 2009).
- Métrica: % de viajes iniciados desde el widget → ≥ 15 % a los 60 días.
- Esfuerzo: M (comparte la extensión con B8 y B12) · Riesgo / ética: inicio accidental. Lo confirman la háptica y la Live Activity, y se deshace en la app. Sin permiso "Siempre", el widget abre la app y lo explica.

### Fase 3 · Apuestas (requieren servidor y revisión de privacidad)

### B15. La parada habla: señales de la comunidad
- Principio(s): 6 Prueba social · Paso del ciclo: recompensa (tribu y caza)
- Hoy: BusNap no tiene servidor ni dependencias externas (README). La única señal comunitaria es la atribución de OpenStreetMap (`BottomSheetContent.swift:150`).
- Propuesta: con aceptación explícita ("Ayuda a otros viajeros"), datos anónimos y agregados:
  - En la burbuja de la parada: "Hoy 38 personas se bajaron aquí con BusNap", solo si son ≥ 20 (umbral de anonimato).
  - "¿Ya pasó tu ruta?": quien viaja comparte la posición del camión en la ruta con quien espera más adelante, como Transit GO. Recompensa: "Ayudaste a 12 personas este mes". Con modo anónimo.
- Por qué funciona: la norma del grupo y el lugar más cercanos es la más efectiva (Goldstein, Cialdini & Griskevicius 2008). La comunidad como función (Transit GO). El reconocimiento motiva cuando trae beneficio mutuo (Hamari & Koivisto 2013).
- Métrica: % de aceptación; reportes por día; personas ayudadas.
- Esfuerzo: L · Riesgo / ética: ubicación de personas reales. Requiere servidor, actualizar `LEGAL.md`, aviso de privacidad, umbral de anonimato y protección contra abuso. Solo se decide si las fases 1 y 2 muestran retención.

## 4. Hoja de ruta

| Fase | Mejoras | Duración estimada | Resultado esperado |
|---|---|---|---|
| **1. Ganancias rápidas** | iOS 17, B16 alarma normal o silenciosa, B17 "Pide tu parada", B1 llegada, B2 ¿a tiempo?, B19 red de seguridad, B3 feedback, B4 cae la noche, B5 un toque, B6 primera vez, B7 reseña | 3–4 semanas | La alarma se adapta a dónde estás y siempre suena; el viaje tiene principio y final emocionales; empezar cuesta 1 toque. Termina con 20 viajes reales, 20 alarmas a tiempo y 5 personas |
| **2. Núcleo** | B8 Live Activity, B9 1 de 3, B10 minutos tranquilos, B11 paradas, B12 atajos, B13 sugerencia, B14 compartir, B18 te pasaste, B20 llego 6:51, B21 widget | 4–6 semanas | BusNap se usa sin abrir la app; el progreso se acumula |
| **3. Apuestas** | B15 comunidad | Por decidir | Solo con datos de las fases 1 y 2 |

Orden dentro de la fase 1: mínimo iOS 17 (antes de escribir código nuevo) → B16 y B17 (momento crítico, con prueba en dispositivo) → B1 y B2 (la llegada que hoy falta) → B19 → créditos de OpenStreetMap y aviso de app independiente en `LEGAL.md` → B5 y B3 → B4 → B6 → B7.

## 5. Lo que no haremos

| Patrón | Por qué no |
|---|---|
| Rachas diarias o semanales | Viajar depende del trabajo, la escuela o las vacaciones, no de la app. Una racha rota castiga la vida del usuario (puerta ética 5). |
| Clasificaciones competitivas | En una app utilitaria no hay contra quién competir; el reconocimiento solo motiva con reciprocidad (Hamari & Koivisto 2013). |
| Notificaciones para "reenganchar" ("Hace días que no viajas") | Sin valor para el usuario en ese momento (puerta ética 6). |
| Cualquier feedback durante el descanso | Despertaría antes de tiempo; el momento crítico manda. |
| Celebrar durante la alarma | Se celebra después de deslizar, nunca antes. |
| "Más de 10 000 usuarios" o cifras de ejemplo | Decir en vez de mostrar; y si no son reales, mentir. |
| Recompensas al azar (cajas sorpresa, puntos) | La recompensa variable sale de información real del viaje. |
| Pedir reseña al abrir o tras un fallo | Apple lo desaconseja y genera reseñas malas. |
| Mascota en todas las pantallas | Personalidad dosificada: la luna y el amanecer ya son la identidad. |
| "Posponer" en la alarma | Cinco minutos más en un camión son una parada perdida. Para eso existe la alarma silenciosa. |
| Aviso por radio en metros | La gente piensa en minutos ("5 min antes"); los metros obligan a hacer cuentas medio dormido. |
| Urgencia o escasez ("solo hoy", relojes de presión), contenido que caduca | Presionar no ayuda a llegar; es la manipulación que la puerta ética descarta. |
| Red de amigos dentro de la app | Pide cuentas y datos personales. Compartir se hace con las apps que la persona ya usa (B20). |
| Colores oficiales de Va y Ven | No es una app oficial (`LEGAL.md` §3); la paleta "Noche segura" es la identidad. |

## 6. Plan de medición

BusNap no usa SDK de terceros y así debe seguir. Se mide con:

- **App Store Connect, Analytics:** retención D1, D7 y D28, sesiones y valoración (solo usuarios que aceptan compartir datos con desarrolladores).
- **Registro local de viajes** (B10), que el propio usuario ve: viajes iniciados, llegadas, cancelaciones, respuestas de B2. No sale del teléfono.
- **TestFlight:** grupos de prueba por fase y comentarios dentro de la app.
- **Pruebas con 5 usuarios por fase** (en un camión real si se puede): prueba de 2 segundos en cada pantalla nueva, tiempo de abrir a viaje activo y "¿qué sentiste al llegar?".
- **MetricKit:** batería y rendimiento, para comprobar que la Live Activity no gasta de más.

| Métrica | Hoy | Meta |
|---|---|---|
| Abrir → viaje activo desde favorito | 2 toques + revisión | ≤ 1 toque, ≤ 3 s |
| Llegadas con "Justo a tiempo" | sin dato | ≥ 85 % |
| Usuarios nuevos con un viaje en 24 h | sin dato | ≥ 50 % |
| Usuarios con ≥ 2 favoritos el día 7 | sin dato | ≥ 50 % |
| Retención D28 (App Store Connect) | línea base al lanzar la fase 1 | +20 % relativo tras la fase 2 |
| Valoración media | sin dato | ≥ 4.6 |

Métrica de valor que acompaña a la retención: **% de llegadas "Justo a tiempo"**. Si la retención sube y esta baja, algo va mal.

## 7. Diseños

Los componentes base (variables de color, iconos, barra de estado, botón, fila de favorito y tira del viaje) están en Figma, en el archivo "BusNap · Plan Hook". El plan Starter de Figma agotó las llamadas del MCP, así que las pantallas se dibujaron en Canva, en el diseño "BusNap · Plan Hook — pantallas": 9 páginas de 1920 × 1080 con iPhone de 402 × 874 pt, la paleta de `Palette.swift` y notas junto a cada pantalla.

| Página | Frames | Mejora |
|---|---|---|
| 1 | Portada y paleta | — |
| 2 | F8 Modo de alarma: selector y alarma silenciosa | B16 |
| 3 | F9 "Pide tu parada" sobre otra app y respuesta sin abrir la app | B17 |
| 4 | F1 Llegada + ¿a tiempo? | B1, B2 |
| 5 | F2 Mis viajes con "Iniciar", sugerencia por hora y "2 de 3" | B5, B9, B13 |
| 6 | F3 Primera vez (3 pantallas) | B6 |
| 7 | F4 Live Activity y estados de la Dynamic Island | B8 |
| 8 | F5 Viaje con paradas que faltan · F6a Minutos tranquilos | B11, B10 |
| 9 | F6b Hito e imagen para compartir · F7 Señal de comunidad | B14, B15 |

Pendiente en Figma (cuando vuelvan las llamadas, o desde Figma desktop): en el kit, los rellenos ligados a variables perdieron su opacidad (el fondo de la tira y el subtítulo de la fila salen opacos).

### Animaciones

Videos de referencia en `Design/animaciones/`, generados con `Design/Prototipos/animaciones/animaciones.swift`. Cada video muestra la animación a velocidad real, en cámara lenta ×5 y con "Reducir movimiento", junto a su línea de tiempo. Los tiempos y las curvas del código son la especificación para SwiftUI.

| Video | Mejora | Duración | Secuencia |
|---|---|---|---|
| `A1-cae-la-noche.mp4` | B4 | 0.8 s | Háptica `.start` · el mapa pasa a noche (0–0.5 s) · la hoja baja y se va (0–0.32 s) · sube la luna con un rebote leve (0.08–0.62 s) · se dibuja el arco (0.3–0.8 s) · distancia, "Todo va bien, duerme", tira del viaje y "Deshacer" (0.45–0.8 s) |
| `A2-amanecer-llegaste.mp4` | B1 | 0.6 s | Háptica `.success` y sonido corto · el amanecer se aclara a día (0–0.6 s) · el deslizador se va (0–0.25 s) · la campana sube y se vuelve ✓ (0–0.4 s) · "Llegaste a …" y el dato del viaje (0.22–0.5 s) · tarjeta "¿Te desperté a tiempo?" y "Listo" (0.32–0.6 s) |

Con "Reducir movimiento", las dos animaciones son un fundido de 0.3 s y la háptica se mantiene.

En la app: A1 vive en `TripView.playEntrance()` y en el fundido del mapa a la noche de `MapDashboardView`. A2 vive en `WakeHero`, donde alarma y llegada son una sola vista para que la campana se convierta en la palomita sin saltos. Dos cambios frente a los videos, para no caer en el look genérico: la pregunta "¿Te desperté a tiempo?" ya no va dentro de una tarjeta blanca con tres botones iguales, sino directamente sobre el cielo, en una sola banda de 56 pt; y en lugar del texto "Se cierra sola en 6 s", el botón "Listo" se vacía mientras cuenta. Las estrellas y la luna del video no pasaron a la app: sobre el mapa eran adorno, y la luna tapaba el autobús. Para verlo en el simulador sin sonido: argumento de arranque `-demo arrival`.
