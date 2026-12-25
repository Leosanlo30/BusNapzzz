import SwiftUI

struct LeadTimePickerView: View {
    var viewModel: MapDashboardViewModel

    /// El tercer botón muestra el aviso aprendido para este lugar (B2) si no
    /// es 3 ni 5; si no, el personalizado de Ajustes.
    private var options: [AlertLeadTime] {
        let current = viewModel.leadTime.minutes
        let third = [3, 5].contains(current) ? viewModel.settings.customLeadTimeMinutes : current
        return [.threeMinutes, .fiveMinutes, .safeCustom(minutes: third)]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            // Con ruta del Va y Ven el aviso va por paradas, antes de cada bajada.
            Text(viewModel.wakesByStops ? "Avisarme antes de bajar" : "Avisarme antes de llegar")
                .font(.subheadline)
                .fontWeight(.semibold)
                .foregroundStyle(Color.muted)

            HStack(spacing: Space.xs) {
                if viewModel.wakesByStops {
                    ForEach(RoutePlanner.stopsBeforeOptions, id: \.self) { count in
                        let text = count == 1 ? "1 parada" : "\(count) paradas"
                        chip(text, isSelected: viewModel.settings.stopsBefore == count,
                             accessibility: "\(text) antes de bajarte") {
                            viewModel.updateStopsBefore(count)
                        }
                    }
                } else {
                    ForEach(options, id: \.id) { option in
                        chip("\(option.minutes) min", isSelected: viewModel.leadTime.minutes == option.minutes,
                             accessibility: "\(option.minutes) minutos antes") {
                            viewModel.updateLeadTime(option)
                        }
                    }
                }
            }
            .choiceBand()
        }
    }

    private func chip(_ text: String, isSelected: Bool, accessibility: String,
                      action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text)
                .font(.body)
                .choiceSegment(isSelected: isSelected)
        }
        .buttonStyle(.hapticSelection)
        .accessibilityLabel(accessibility)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .animation(.busnapSpring, value: isSelected)
    }
}

/// "Cómo te despierto" (B16): normal o silenciosa, junto al tiempo de aviso,
/// para elegirlo según dónde va el teléfono sin entrar a Ajustes.
struct AlarmModePickerView: View {
    var settings: AppSettings
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // Con letra muy grande, "Silenciosa" necesita todo el ancho.
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: Space.xs)) : AnyLayout(HStackLayout(spacing: Space.xs))
        layout {
            ForEach(AlarmMode.allCases) { mode in
                let isSelected = settings.alarmMode == mode

                Button {
                    settings.alarmMode = mode
                } label: {
                    Label(mode.label, systemImage: mode.icon)
                        .font(.body)
                        .choiceSegment(isSelected: isSelected)
                }
                .buttonStyle(.hapticSelection)
                .accessibilityLabel("Alarma \(mode.label.lowercased())")
                .accessibilityHint(mode.detail)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .animation(.busnapSpring, value: isSelected)
            }
        }
        .choiceBand()
    }
}

/// "¿Cómo viajas?": recalcula la ruta y el radio de alarma.
struct TravelModeBand: View {
    let viewModel: MapDashboardViewModel

    var body: some View {
        HStack(spacing: Space.xs) {
            ForEach(TravelMode.allCases) { mode in
                let isSelected = viewModel.settings.travelMode == mode
                Button {
                    viewModel.updateTravelMode(mode)
                } label: {
                    VStack(spacing: Space.xs) {
                        Image(systemName: mode.icon)
                            .font(.body.weight(.semibold))
                        Text(mode.spokenLabel)
                            .font(.caption)
                    }
                    .padding(.vertical, 6)
                    .choiceSegment(isSelected: isSelected)
                }
                .buttonStyle(.hapticSelection)
                .accessibilityLabel(mode.label)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .animation(.busnapSpring, value: isSelected)
            }
        }
        .choiceBand()
    }
}
