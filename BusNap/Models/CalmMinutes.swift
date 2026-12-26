//
//  CalmMinutes.swift
//  BusNap
//
//  B10: minutos de viaje tranquilo. Un total que solo crece, con el
//  siguiente hito siempre cerca. Sin rachas: viajar depende de la vida, no de la app.
//

import Foundation

nonisolated enum CalmMinutes {
    /// 1 h, 5 h, 10 h, un día, 50 h y 100 h. Después, cada 100 horas.
    static let milestones = [60, 300, 600, 1_440, 3_000, 6_000]

    static func next(after total: Int) -> Int {
        if let next = milestones.first(where: { $0 > total }) { return next }
        return (total / 6_000 + 1) * 6_000
    }

    /// El hito que se cruzó al pasar de `old` a `new`, si alguno.
    static func crossed(from old: Int, to new: Int) -> Int? {
        let milestone = next(after: old)
        return new >= milestone ? milestone : nil
    }

    /// Línea extra en la tarjeta de llegada al cruzar un hito.
    static func milestoneLine(_ milestone: Int) -> String {
        milestone == 1_440
            ? "Un día entero de viaje tranquilo."
            : "\(name(milestone)) de viaje tranquilo."
    }

    /// Texto de la tarjeta para compartir (B14): sin parada ni ubicación.
    static func shareLine(_ milestone: Int) -> String {
        let text = "\(name(milestone)) de viaje tranquilo"
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    static func name(_ milestone: Int) -> String {
        switch milestone {
        case 60: "1 hora"
        case 1_440: "un día entero"
        default: "\(milestone / 60) horas"
        }
    }

    /// "27 min", "2 h", "2 h 40 min".
    static func duration(_ minutes: Int) -> String {
        if minutes < 60 { return "\(minutes) min" }
        let hours = minutes / 60, rest = minutes % 60
        return rest == 0 ? "\(hours) h" : "\(hours) h \(rest) min"
    }
}
