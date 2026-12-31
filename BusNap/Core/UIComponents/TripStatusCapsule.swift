//
//  TripStatusCapsule.swift
//  BusNap
//
//  Responde siempre "¿me está siguiendo?": siguiendo, buscando o sin permiso.
//

import SwiftUI

struct TripStatusCapsule: View {
    enum Status: Equatable {
        case following, searching, lost, noBackgroundLocation

        var title: String {
            switch self {
            case .following: String(localized: "Siguiéndote")
            case .searching: String(localized: "Buscándote…")
            case .lost: String(localized: "GPS perdido")
            case .noBackgroundLocation: String(localized: "Falta un permiso")
            }
        }

        var tint: Color {
            switch self {
            case .following: Color.safe
            case .searching: Color.white.opacity(0.7)
            case .lost: Color.danger
            case .noBackgroundLocation: Color.danger
            }
        }
    }

    let status: Status

    var body: some View {
        HStack(spacing: 8) {
            if status == .searching {
                ProgressView()
                    .controlSize(.mini)
                    .tint(status.tint)
            } else {
                Circle()
                    .fill(status.tint)
                    .frame(width: 9, height: 9)
            }
            Text(status.title)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
        }
        .padding(.horizontal, 16)
        .frame(height: 44)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Estado del GPS: \(status.title)")
    }
}

extension MapDashboardViewModel {
    /// Estado del seguimiento que se muestra durante el viaje.
    var trackingStatus: TripStatusCapsule.Status {
        if permissionState != .authorizedAlways { return .noBackgroundLocation }
        if isGPSLost { return .lost }
        return userCoordinate == nil ? .searching : .following
    }
}
