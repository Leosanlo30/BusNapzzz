//
//  NotificationResponder.swift
//  BusNap
//

import Foundation
import UserNotifications

/// Recibe las respuestas a los avisos (B17). "Ya la pedí" apaga la alarma
/// sin abrir la app; "Abrir" solo trae la app al frente.
///
/// Se registra como delegado al arrancar la app, antes de que iOS entregue
/// una respuesta que la haya despertado. Si la respuesta llega antes de que
/// exista quien la atienda, se guarda y se entrega al conectarlo.
final class NotificationResponder: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationResponder()

    /// Qué hacer con "Ya la pedí".
    var onStopRequested: (() -> Void)? {
        didSet {
            guard pendingStopRequest, let onStopRequested else { return }
            pendingStopRequest = false
            onStopRequested()
        }
    }

    private var pendingStopRequest = false

    func activate() {
        UNUserNotificationCenter.current().delegate = self
        NotificationManager.registerCategories()
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        let action = response.actionIdentifier
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                if action == NotificationManager.stopRequestedAction {
                    NotificationResponder.shared.handleStopRequested()
                }
            }
            completionHandler()
        }
    }

    /// Con BusNap en pantalla, la alarma ya se ve: el aviso no se muestra encima.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        // Con la app abierta los avisos no se muestran (la pantalla ya lo dice),
        // salvo el respaldo: si suena, es porque nada más avisó.
        let isBackup = notification.request.identifier == NotificationManager.backupIdentifier
        completionHandler(isBackup ? [.banner, .sound, .list] : [])
    }

    private func handleStopRequested() {
        if let onStopRequested {
            onStopRequested()
        } else {
            pendingStopRequest = true
        }
    }
}
