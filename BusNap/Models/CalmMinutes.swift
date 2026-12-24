//
//  CalmMinutes.swift
//  BusNap
//
//  B10: minutos de viaje sin vigilar la parada. Un total que solo crece, con el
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

    static func totalLine(_ total: Int) -> String {
        "Llevas \(duration(total, minutesUpTo: 59)) de viaje sin vigilar tu parada"
    }

    static func nextLine(_ total: Int) -> String {
        let milestone = next(after: total)
        return "Te faltan \(duration(milestone - total, minutesUpTo: 60)) para \(name(milestone))"
    }

    /// Línea extra en la tarjeta de llegada al cruzar un hito.
    static func milestoneLine(_ milestone: Int) -> String {
        milestone == 1_440
            ? "Ya es un día entero de viaje sin vigilar tu parada."
            : "Ya son \(name(milestone)) de viaje sin vigilar tu parada."
    }

    /// Texto de la tarjeta para compartir (B14): sin parada ni ubicación.
    static func shareLine(_ milestone: Int) -> String {
        let text = "\(name(milestone)) de viaje sin vigilar mi parada"
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    /// El hito más alto ya alcanzado.
    static func reached(_ total: Int) -> Int? {
        guard total >= milestones[0] else { return nil }
        if total >= 6_000 { return total / 6_000 * 6_000 }
        return milestones.last { $0 <= total }
    }

    static func name(_ milestone: Int) -> String {
        switch milestone {
        case 60: "1 hora"
        case 1_440: "un día entero"
        default: "\(milestone / 60) horas"
        }
    }

    private static func duration(_ minutes: Int, minutesUpTo limit: Int) -> String {
        if minutes <= limit { return "\(minutes) min" }
        let hours = minutes / 60, rest = minutes % 60
        return rest == 0 ? "\(hours) h" : "\(hours) h \(rest) min"
    }
}
