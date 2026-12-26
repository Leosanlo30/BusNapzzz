//
//  TripColor.swift
//  BusNap
//

import SwiftUI

/// Color que el usuario da a cada destino. Se guarda por nombre en `Destination`.
nonisolated enum TripColor: String, CaseIterable, Identifiable, Sendable {
    case coral, ambar, verde, turquesa, azul, ciruela

    var id: String { rawValue }

    var label: String {
        switch self {
        case .coral: "Coral"
        case .ambar: "Ámbar"
        case .verde: "Verde"
        case .turquesa: "Turquesa"
        case .azul: "Azul"
        case .ciruela: "Ciruela"
        }
    }

    var color: Color { Color(uiColor: UIColor(hex: hex)) }

    /// Misma luz y fuerza, y un poco hacia el agua, para que combinen entre sí.
    /// Un icono blanco encima se ve (3:1 o más).
    var hex: Int {
        switch self {
        case .coral: 0xBD684F
        case .ambar: 0xAE7627
        case .verde: 0x479760
        case .turquesa: 0x079697
        case .azul: 0x398BC2
        case .ciruela: 0xAB68A1
        }
    }

    /// Color inicial según el icono, para que una lista nueva ya se distinga.
    static func suggested(forIcon icon: String?) -> TripColor {
        switch icon {
        case "house.fill": .coral
        case "briefcase.fill": .azul
        case "graduationcap.fill": .verde
        case "dumbbell.fill": .ambar
        case "bag.fill": .ciruela
        default: .turquesa
        }
    }
}
