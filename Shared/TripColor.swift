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

    /// Tonos con contraste suficiente para un icono blanco encima.
    var color: Color {
        if PaletteOption.current != .actual { return Color(uiColor: UIColor(hex: calmHex)) }
        return switch self {
        case .coral: Color(red: 0.87, green: 0.33, blue: 0.29)
        case .ambar: Color(red: 0.78, green: 0.45, blue: 0.05)
        case .verde: Color(red: 0.27, green: 0.56, blue: 0.24)
        case .turquesa: Color(red: 0.07, green: 0.53, blue: 0.55)
        case .azul: Color(red: 0.22, green: 0.46, blue: 0.71)
        case .ciruela: Color(red: 0.62, green: 0.27, blue: 0.50)
        }
    }

    /// Los mismos tonos con menos saturación: identifican el destino sin
    /// competir con el botón ni con la hora de la alarma. Icono blanco ≥ 4.6:1.
    private var calmHex: Int {
        switch self {
        case .coral: 0xB65A4E
        case .ambar: 0x9A6A2A
        case .verde: 0x4E7F52
        case .turquesa: 0x2F7F80
        case .azul: 0x4672A3
        case .ciruela: 0x8A5478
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
