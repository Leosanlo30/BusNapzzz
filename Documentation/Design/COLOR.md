# Color: cómo se logra que combine

Investigación del 25 de diciembre de 2026. Complementa la sección 4 de `GUIA_DE_DISENO.md`.
Las medidas salen de las capturas oficiales de 18 pantallas de apps en la App Store y de las de BusNap, en OKLCH (L luz, C fuerza, H tono).

## 1. El problema de BusNap

La paleta no está mal: la app vive en dos mundos.

| | Viaje, Alarma, Llegada | Inicio, Preparar, Ajustes |
|---|---|---|
| Fondo oscuro | Noche `#06191D`, tono 213 (verde agua) | Negro puro y `#1C1C1E`, tono 286 (tira a morado) |
| Fondo claro | Crema de la mañana `#FFF7E6`, tono 86 | `#F2F2F7`, tono 286 |
| Mapa | Noche con velo de cenote | Azul marino de Apple |
| Tu camino | Agua | Color oficial de la ruta |
| Otros | Ninguno | Coral, azul y verde con fuerza distinta (C 0.12 a 0.18) |

En Preparar, además, el agua llena (9.8 % de la pantalla) pesa más que el botón de la alarma (7.7 %).

## 2. Qué hacen las apps que sí combinan

| App | Qué hace | Qué tomamos |
|---|---|---|
| Google Maps | Cambió su azul por verde agua; según [Android Authority](https://www.androidauthority.com/google-maps-android-teal-3507581), porque combina mejor con su paleta (Google no dio la razón). [Un tono oscuro para la acción y uno claro para lo demás](https://9to5google.com/2024/12/10/google-maps-teal-color/) | Un color en varios tonos, no varios colores |
| Oura | Casi todo neutro frío (tono 237 a 267); en las pantallas de datos, un solo color, entre 1 y 2 % (Inicio lleva una foto azul). [Sistema de color por significado](https://instrument.com/work/oura-app) | Los grises también llevan el tono de la marca |
| Sleep Cycle | La noche verde azul se vuelve durazno; naranja solo en el puntaje y el ícono | Noche y sol son la misma escena |
| Headspace | El sueño es otro mundo completo: 93 % de la pantalla en un tono | El fondo es parte de la marca |
| Calm | 68 % de la pantalla en un solo azul | Igual |
| AllTrails | Texto y botones en verde casi negro; un solo verde vivo | Nada es negro puro |
| Uber y Apple Maps | 98 % neutro y un acento | Un solo botón fuerte |
| Citymapper y Transit | El color de la línea es un dato y va en su placa | El color oficial, solo en el número de ruta |

Capturas: fichas de la App Store de cada app. Paletas de marca: [Mobbin Colors](https://mobbin.com/colors/brand).

## 3. Por qué funciona

1. **Tonos cercanos combinan; la luz los separa.** La preferencia y la armonía de un par suben cuando los tonos se parecen, y la preferencia sube con el contraste de luz ([Schloss y Palmer, 2011](https://pmc.ncbi.nlm.nih.gov/articles/PMC3037488)).
2. **Un solo color contrario gana.** Un color gusta más como figura cuando el fondo tiene el tono contrario (mismo estudio, que pone de ejemplo la luna dorada sobre el cielo azul). Es el sol de BusNap sobre la noche.
3. **Lo natural gusta por lo que recuerda.** Preferimos los colores de cosas que nos gustan, como el cielo despejado y el agua limpia ([Palmer y Schloss, 2010](https://pmc.ncbi.nlm.nih.gov/articles/PMC2889342)).
4. **Lo oscuro lleva más color, no menos.** Una sombra real baja la luz y sube la saturación; oscurecer con negro apaga ([Learn UI Design](https://www.learnui.design/blog/color-in-ui-design-a-practical-framework.html)). El negro puro [se ve poco natural](https://www.refactoringui.com/previews/building-your-color-palette).
5. **Los colores sueltos se acercan al principal.** Google gira el tono de cada color hacia el de la marca, la mitad de la distancia y 15° como máximo, sin que deje de reconocerse ([Material Color Utilities](https://github.com/material-foundation/material-color-utilities)).
6. **Mismo peso visual.** Stripe busca que en cada nivel ningún color parezca más importante que otro ([Stripe](https://stripe.com/blog/accessible-color-systems)).
7. **El gris lleva el tono del acento.** La diferencia es sutil, pero [se siente más armonioso](https://www.radix-ui.com/colors/docs/palette-composition/composing-a-palette). Google sugiere mezclar 8 % del color de marca en el fondo oscuro ([Material](https://m2.material.io/design/color/dark-theme)).
8. **Color de fondo en un solo control.** Apple pide no llenar de color varios botones a la vez ([Color](https://developer.apple.com/design/human-interface-guidelines/color)).

En contra: Apple [prefiere los fondos del sistema](https://developer.apple.com/design/human-interface-guidelines/dark-mode) porque distinguen lo que está al frente. Si se usan propios, cada nivel debe ser más claro que el anterior.
Y Google Maps enseña el riesgo: Elizabeth Laraki, que diseñó el Maps de 2007, sintió el cambio de 2023 [más frío y menos humano](https://tech.yahoo.com/apps/articles/ex-google-maps-designer-doesnt-203507588.html). Por eso el claro de BusNap es cálido.

## 4. Reglas

- Toda la app usa la misma luz: **de noche, el cenote; de día, la mañana de la llegada.**
- Agua en tres tonos: vivo (lo que se toca y tu camino), medio (lo elegido) y profundo (fondos).
- Un solo relleno fuerte por pantalla: el sol, y solo para la alarma.
- El color oficial de la ruta va en su número, no en la línea ni en los pasos.
- Un color nuevo se acerca 10° al agua y lleva la misma luz y fuerza que los demás.
- Nada de gris del sistema junto a la noche.

## 5. Tonos en prueba (`-paleta 2`)

| | Oscuro | Claro |
|---|---|---|
| Fondo | `#031B20` | `#FCF7EB` |
| Tarjeta | `#0B292E` | `#FEFDF8` |
| Banda y botones de apoyo | `#1A3A3D` | `#E6EFEC` |
| Elegido / su texto | `#0A6B6E` / `#E6FBFA` | `#AEE4E0` / `#004749` |
| Texto de apoyo | `#A4BDC0` | `#435C5F` |
| Tus lugares | coral `#BD684F`, ámbar `#AE7627`, verde `#479760`, turquesa `#079697`, azul `#398BC2`, ciruela `#AB68A1` | iguales |

Agua, sol, coral de error e ícono no cambian. El contraste de texto más bajo es 5.4:1; el blanco sobre los íconos de tus lugares, 3.6:1 (el mínimo para íconos es 3:1).

`-paleta 1` conserva los fondos del sistema y armoniza lo demás. `-paleta 3` es la 2 con cielo arriba en Inicio; le falta subir el contraste del texto del buscador.
