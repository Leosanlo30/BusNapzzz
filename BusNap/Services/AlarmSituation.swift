//
//  AlarmSituation.swift
//  BusNap
//

import UIKit
import LocalAuthentication

/// Dónde está la atención de la persona cuando llega a la zona de alarma (B17).
enum AlarmSituation: Equatable, Sendable {
    /// BusNap en pantalla: se ve la pantalla de amanecer.
    case appOpen
    /// Teléfono desbloqueado, en otra app: basta con "Pide tu parada".
    case phoneInUse
    /// Pantalla bloqueada o en el bolsillo: alarma completa.
    case phoneLocked

    /// Regla a prueba de fallos: solo es "en uso" si hay código y los datos
    /// protegidos están disponibles (pantalla desbloqueada). Sin código, iOS
    /// los deja disponibles siempre y no se puede saber: se trata como bloqueado.
    nonisolated static func classify(appIsActive: Bool, protectedDataAvailable: Bool, hasPasscode: Bool) -> AlarmSituation {
        if appIsActive { return .appOpen }
        if protectedDataAvailable && hasPasscode { return .phoneInUse }
        return .phoneLocked
    }
}

protocol AlarmSituationProviding: AnyObject {
    func currentSituation() -> AlarmSituation
}

/// Lee la situación real del sistema.
final class SystemAlarmSituation: AlarmSituationProviding {
    func currentSituation() -> AlarmSituation {
        let application = UIApplication.shared
        return AlarmSituation.classify(
            appIsActive: application.applicationState == .active,
            protectedDataAvailable: application.isProtectedDataAvailable,
            hasPasscode: LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
        )
    }
}
