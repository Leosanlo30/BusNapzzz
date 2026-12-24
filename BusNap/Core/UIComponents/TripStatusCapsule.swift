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
            case .following: "Siguiéndote"
            case .searching: "Buscando tu ubicación…"
            case .lost: "GPS perdido"
            case .noBackgroundLocation: "Sin ubicación en segundo plano"
            }
        }

        var tint: Color {
            switch self {
            case .following: Color.safe
            case .searching: Color(UIColor.systemOrange)
            case .lost: Color(UIColor.systemRed)
            case .noBackgroundLocation: Color(UIColor.systemRed)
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
