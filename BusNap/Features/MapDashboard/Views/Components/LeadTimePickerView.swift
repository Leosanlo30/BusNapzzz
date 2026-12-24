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
            Text("Avisarme antes de llegar")
                .font(.subheadline)
                .fontWeight(.semibold)
                .foregroundStyle(Color.muted)

            HStack(spacing: Space.xs) {
                ForEach(options, id: \.id) { option in
                    let isSelected = viewModel.leadTime.minutes == option.minutes

                    Button(action: {
                        viewModel.updateLeadTime(option)
                    }) {
                        Text("\(option.minutes) min")
                            .font(.body)
                            .choiceSegment(isSelected: isSelected)
                    }
                    .buttonStyle(.hapticSelection)
                    .accessibilityLabel("\(option.minutes) minutos antes")
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                    .animation(.busnapSpring, value: isSelected)
                }
            }
            .choiceBand()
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
