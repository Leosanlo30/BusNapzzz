//
//  Palette.swift
//  BusNap
//
//  Paleta "Noche segura". Cada color tiene un solo trabajo:
//  - night: el fondo del viaje. Descanso.
//  - moonlight: la ruta y el autobús. Calma, guía.
//  - safe: "todo bien, te sigo". Solo estados correctos.
//  - sunrise: despertar. Solo la alarma y el punto donde suena.
//  Contraste verificado (texto ≥ 4.5:1): moonlight 9.9, safe 9.6 y sunrise 11.5
//  sobre night; night sobre sunrise 11.5.
//

import SwiftUI

extension Color {
    /// Azul noche del fondo del viaje.
    static let night = Color(red: 0.043, green: 0.082, blue: 0.188)        // #0B1530
    /// Azul luna: ruta, autobús y acentos sobre fondo oscuro.
    static let moonlight = Color(red: 0.612, green: 0.761, blue: 1.0)      // #9CC2FF
    /// Verde de seguridad: GPS correcto, alarma lista.
    static let safe = Color(red: 0.239, green: 0.839, blue: 0.549)         // #3DD68C
    /// Ámbar de amanecer: la alarma.
    static let sunrise = Color(red: 1.0, green: 0.769, blue: 0.420)        // #FFC46B
    /// Durazno del final del degradado de la alarma.
    static let sunriseDeep = Color(red: 1.0, green: 0.624, blue: 0.353)    // #FF9F5A
    /// Luz de la mañana: el paso del amanecer al día al llegar.
    static let morning = Color(red: 1.0, green: 0.847, blue: 0.616)        // #FFD89D
    /// Día: el cielo de "Llegaste". Solo después de deslizar.
    static let day = Color(red: 1.0, green: 0.965, blue: 0.910)            // #FFF6E8

    /// Ruta y autobús. Nombre heredado: antes era el ámbar del atardecer.
    static let dusk = moonlight
    /// Contorno y noche del mapa Caricatura.
    static let ink = Color(red: 0.13, green: 0.10, blue: 0.28)
    static let cartoonRed = Color(red: 0.96, green: 0.33, blue: 0.30)
}
