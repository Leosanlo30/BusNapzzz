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
| Citymapper y Transit | El color de la línea es un dato: identifica la ruta | El color oficial es de la ruta: su número y su línea |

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

## 4. Lo que se probó y no gustó

- Fondos teñidos y tres paletas nuevas.
- Llevar el cenote y la crema a todos los fondos: no todo tiene que ser del mismo color, solo algunas partes.
- Pintar el camino en agua en Preparar: la línea lleva el color de su ruta.

Referencias que marcaron la dirección, medidas igual que las demás:

| Pantalla | Blanco o gris | Color |
|---|---|---|
| Grab, elegir viaje | 88 % | 7 % verde: el botón, el borde de lo elegido y la ruta |
| Bolt, elegir viaje (sin el mapa) | 89 % | 9 % verde: el botón y el borde de lo elegido |
| Careem, inicio | 70 % | Encabezado y un anuncio en verde; lo demás, dibujos |
| BusNap, Preparar, antes | 68 % oscuro, 83 % claro | Tres rellenos de agua pesaban más que el botón |
| BusNap, Preparar, nueva | 88 % en los dos | 7 % sol; lo demás, detalles |

## 5. Reglas

- **Domina el blanco o el negro**, según el modo. Los grises son neutros, sin morado.
- **Un solo bloque de color por pantalla.** En Inicio es la tarjeta de tu viaje.
- **Un solo relleno fuerte:** el sol, y solo para la alarma.
- **Lo elegido lleva borde de agua**, no relleno.
- **El color pequeño informa.** Si se quita y no se pierde un dato, sobra:
  - sol: a qué hora despiertas;
  - agua: lo que se toca, los días que viajaste, la ventaja de la ruta;
  - rojo: "Hoy ya no pasa", falta un permiso;
  - color oficial: el número de la ruta y su línea, en el mapa y en los pasos. Con borde fino en el mapa: sin él, la amarilla se pierde de día y la azul marino, de noche.
- Un color nuevo se acerca 10° al agua y lleva la misma luz y fuerza que los demás.
- La información nunca va solo en el color: siempre hay texto o ícono.

## 6. Tonos

| | Oscuro | Claro |
|---|---|---|
| Fondo | `#000000` | `#FFFFFF` |
| Tarjeta | `#171A1A` | `#F3F6F6` |
| Banda y botones de apoyo | `#232728` | `#EAEEEE` |
| Borde de lo elegido | `#5FD4CF` | `#0A6B6E` |
| Texto de apoyo | `#A8AFB0` | `#555E60` |
| Tarjeta de tu viaje | `#145257` a `#0D3A40` | igual |
| Tus lugares | coral `#BD684F`, ámbar `#AE7627`, verde `#479760`, turquesa `#079697`, azul `#398BC2`, ciruela `#AB68A1` | iguales |

Agua, sol, rojo de error e ícono no cambian. El contraste de texto más bajo es 5.4:1; el blanco sobre los íconos de tus lugares, 3.6:1 (el mínimo para íconos es 3:1).

El mapa grande conserva el azul marino de Apple de noche; con los edificios 3D, un velo encima lo mancha.
