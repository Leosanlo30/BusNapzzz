import SwiftUI

struct LeadTimePickerView: View {
    var viewModel: MapDashboardViewModel

    /// Minutos o paradas en la misma banda: al llegar la ruta, unas dan paso a las otras.
    private enum Lead: Hashable {
        case minutes(Int), stops(Int)
    }

    /// El tercer botón muestra el aviso aprendido para este lugar (B2) si no
    /// es 3 ni 5; si no, el personalizado de Ajustes.
    private var options: [Lead] {
        if viewModel.wakesByStops { return RoutePlanner.stopsBeforeOptions.map(Lead.stops) }
        let current = viewModel.leadTime.minutes
        let third = [3, 5].contains(current) ? viewModel.settings.customLeadTimeMinutes : current
        // Si el propio también es 3 o 5, no se repite.
        return ([3, 5] + [third].filter { ![3, 5].contains($0) }).map(Lead.minutes)
    }

    private var selection: Lead {
        viewModel.wakesByStops ? .stops(viewModel.settings.stopsBefore) : .minutes(viewModel.leadTime.minutes)
    }

    var body: some View {
        ChoiceBand(options: options, selection: selection, name: spoken, select: select) { lead in
            Text(short(lead)).font(.body)
        }
    }

    private func select(_ lead: Lead) {
        switch lead {
        case .minutes(let minutes): viewModel.updateLeadTime(.from(minutes: minutes))
        case .stops(let count): viewModel.updateStopsBefore(count)
        }
    }

    private func short(_ lead: Lead) -> String {
        switch lead {
        case .minutes(let minutes): String(localized: "\(minutes) min antes")
        case .stops(1): String(localized: "1 parada antes")
        case .stops(let count): String(localized: "\(count) paradas antes")
        }
    }

    private func spoken(_ lead: Lead) -> String {
        switch lead {
        case .minutes(let minutes): String(localized: "\(minutes) minutos antes")
        case .stops(1): String(localized: "1 parada antes de bajarte")
        case .stops(let count): String(localized: "\(count) paradas antes de bajarte")
        }
    }
}

/// "Cómo te despierto" (B16): normal o silenciosa, junto al tiempo de aviso,
/// para elegirlo según dónde va el teléfono sin entrar a Ajustes.
struct AlarmModePickerView: View {
    var settings: AppSettings
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // Con letra muy grande, "Silenciosa" necesita todo el ancho.
        ChoiceBand(options: AlarmMode.allCases, selection: settings.alarmMode, isVertical: typeSize.isAccessibilitySize,
                   name: { String(localized: "Alarma \($0.label.lowercased())") }, hint: \.detail,
                   select: { settings.alarmMode = $0 }) { mode in
            Label(mode.label, systemImage: mode.icon).font(.body)
        }
    }
}

/// "¿Cómo viajas?": recalcula la ruta y el radio de alarma.
struct TravelModeBand: View {
    let viewModel: MapDashboardViewModel

    var body: some View {
        ChoiceBand(options: TravelMode.allCases, selection: viewModel.settings.travelMode,
                   name: \.label, select: viewModel.updateTravelMode) { mode in
            // En un renglón: lo que mide de menos es para el mapa.
            HStack(spacing: 6) {
                Image(systemName: mode.icon).font(.subheadline.weight(.semibold))
                Text(mode.spokenLabel).font(.subheadline)
            }
        }
    }
}
