import SwiftUI

struct Ringtone: Identifiable, Hashable {
    var id: String { filename }
    let name: String
    let filename: String
}

let ringtones: [Ringtone] = [
    Ringtone(name: String(localized: "Clásica"), filename: "alarm"),
    Ringtone(name: String(localized: "Pulso"), filename: "alarm2"),
    Ringtone(name: String(localized: "Amanecer"), filename: "alarm3"),
]

/// Ajustes responde una pregunta: ¿está todo listo para despertarme? Lo que
/// cambia en cada viaje no está aquí, está en la hoja del viaje.
struct SettingsView: View {
    @Bindable var viewModel: MapDashboardViewModel

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    ReadinessSection(viewModel: viewModel)
                    AlarmSettingsSection(viewModel: viewModel)
                    Section {
                        TravelModePicker(viewModel: viewModel)
                            .tint(Color.link)
                        NavigationLink("Mapa y distancias") { MapSettingsView(settings: viewModel.settings) }
                        NavigationLink("Ayuda y legal") { HelpView(settings: viewModel.settings) }
                    }
                    #if DEBUG
                    if viewModel.canSimulateRide { rideSimulationSection }
                    #endif
                }
                .listRowBackground(Color.surface)
            }
            .onGround()
            .navigationTitle("Ajustes")
        }
        .onDisappear { AudioManager.shared.stopPreview() }
    }

    #if DEBUG
    /// Solo versiones de prueba: un viaje real de Mérida sin moverse.
    private var rideSimulationSection: some View {
        Section {
            Button("Simular viaje") { viewModel.simulateRide() }
                .disabled(viewModel.isTripActive)
        } footer: {
            Text("Recorre de San Juan a Paseo de Montejo sin moverte. Solo aparece en versiones de prueba.")
        }
    }
    #endif
}

// MARK: - ¿Todo listo?

/// Primero, porque sin estos dos permisos la alarma puede no despertarte.
private struct ReadinessSection: View {
    let viewModel: MapDashboardViewModel
    @Environment(\.openURL) private var openURL

    private var hasLocation: Bool { viewModel.permissionState == .authorizedAlways }
    private var hasNotifications: Bool { viewModel.notificationPermission == .authorized }
    private var isReady: Bool { hasLocation && hasNotifications }

    var body: some View {
        Section {
            HStack(spacing: Space.m) {
                Image(systemName: isReady ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .font(.largeTitle)
                    .foregroundStyle(isReady ? Color.safe : .danger)
                    .fixedGlyph()
                    .accessibilityHidden(true)
                Text(isReady ? "Listo para despertarte" : "Falta un permiso")
                    .font(.title3.weight(.semibold))
            }
            .padding(.vertical, Space.s)
            .accessibilityElement(children: .combine)

            permission(String(localized: "Ubicación"), isOK: hasLocation, value: locationText)
            permission(String(localized: "Notificaciones"), isOK: hasNotifications, value: notificationText)

            if !isReady, let url = URL(string: UIApplication.openSettingsURLString) {
                Button("Abrir Ajustes del iPhone") { openURL(url) }
            }
        } footer: {
            if !isReady {
                Text("Pon la ubicación en \"Siempre\" y activa las notificaciones.")
            }
        }
    }

    private func permission(_ title: String, isOK: Bool, value: String) -> some View {
        LabeledContent(title) {
            Text(value).foregroundStyle(isOK ? Color.muted : .danger)
        }
    }

    private var locationText: String {
        switch viewModel.permissionState {
        case .authorizedAlways: String(localized: "Siempre")
        case .authorizedWhenInUse: String(localized: "Solo al usar la app")
        case .denied: String(localized: "Desactivada")
        case .restricted: String(localized: "Restringida")
        case .notDetermined: String(localized: "Se pide al iniciar")
        }
    }

    private var notificationText: String {
        switch viewModel.notificationPermission {
        case .authorized: String(localized: "Activadas")
        case .denied: String(localized: "Desactivadas")
        case .notDetermined: String(localized: "Se pide al iniciar")
        }
    }
}

// MARK: - Alarma

private struct AlarmSettingsSection: View {
    let viewModel: MapDashboardViewModel

    var body: some View {
        @Bindable var settings = viewModel.settings
        let isSilent = settings.alarmMode == .silent

        Section {
            AlarmModePicker(settings: settings)
                .tint(Color.link)
            // Solo lo que aplica a lo que elegiste.
            if isSilent {
                Toggle("Si no respondo en 1 min, que suene", isOn: $settings.escalatesSilentAlarm)
            } else {
                NavigationLink {
                    RingtonePickerView(selectedRingtone: $settings.ringtoneName)
                } label: {
                    LabeledContent("Tono", value: ringtones.first { $0.filename == settings.ringtoneName }?.name
                                   ?? settings.ringtoneName)
                }
                Toggle("Vibración", isOn: $settings.vibrationEnabled)
            }
            // Las dos a la vista: un toque.
            LabeledContent("Avisarme en") {
                Picker("Avisarme en", selection: $settings.wakeUnit) {
                    ForEach(WakeUnit.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
                .fixedSize()
            }
            Stepper(value: $settings.customLeadTimeMinutes, in: 1...19) {
                LabeledContent("Aviso propio", value: "\(settings.customLeadTimeMinutes) min")
                    .monospacedDigit()
            }
            .onChange(of: settings.customLeadTimeMinutes) { _, minutes in
                // Si está en uso, se actualiza al momento.
                if case .custom = viewModel.leadTime { viewModel.updateLeadTime(.safeCustom(minutes: minutes)) }
            }
            Button("Probar alarma") {
                if isSilent {
                    AudioManager.shared.previewVibration()
                } else {
                    AudioManager.shared.previewSound(named: settings.ringtoneName, vibrate: settings.vibrationEnabled)
                }
            }
            .disabled(viewModel.isTripActive)
        } header: {
            Text("Alarma")
        } footer: {
            Text((isSilent ? "" : String(localized: "Suena aun en silencio. Sube el volumen.") + "\n")
                 + String(localized: "Sin ruta de camión, siempre en minutos."))
        }
        .animation(.busnapSnap, value: isSilent)
    }
}

// MARK: - Mapa

private struct MapSettingsView: View {
    @Bindable var settings: AppSettings

    var body: some View {
        Form {
            Group {
                Section {
                    Picker("Tipo de mapa", selection: $settings.mapStyle) {
                        ForEach(MapStyleOption.allCases) { Text($0.label).tag($0) }
                    }
                    Toggle("Paradas de transporte", isOn: $settings.showsTransitStops)
                    Toggle("Tráfico", isOn: $settings.showsTraffic)
                    Toggle("Edificios en 3D", isOn: $settings.showsRealisticElevation)
                    Toggle("Seguirme durante el viaje", isOn: $settings.followsUserDuringTrip)
                }
                Section {
                    Toggle("Usar siempre el mapa sin conexión", isOn: $settings.alwaysUsesOfflineMap)
                } footer: {
                    Text("Úsalo para no gastar datos.")
                }
                Section {
                    Picker("Distancias", selection: $settings.distanceUnit) {
                        ForEach(DistanceUnit.allCases) { Text($0.label).tag($0) }
                    }
                }
            }
            .listRowBackground(Color.surface)
        }
        .onGround()
        .tint(Color.link)
        .navigationTitle("Mapa y distancias")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Ayuda

private struct HelpView: View {
    let settings: AppSettings
    @State private var showsGuide = false

    var body: some View {
        Form {
            Group {
                Section {
                    Button("Ver cómo funciona") { showsGuide = true }
                        .fullScreenCover(isPresented: $showsGuide) {
                            StartGuideView(settings: settings, button: String(localized: "Listo")) { showsGuide = false }
                        }
                }
                Section {
                    NavigationLink("Aviso de privacidad") { LegalDocumentView(.privacy) }
                    NavigationLink("Términos de uso") { LegalDocumentView(.terms) }
                    NavigationLink("Créditos y avisos") { CreditsView() }
                    LabeledContent("Versión", value: appVersion)
                } footer: {
                    Text("BusNap es independiente de la Agencia de Transporte de Yucatán (ATY). Rutas y paradas: datos de la ATY. Otras paradas © colaboradores de OpenStreetMap. El tiempo estimado usa Mapas de Apple.")
                }
            }
            .listRowBackground(Color.surface)
        }
        .onGround()
        .navigationTitle("Ayuda y legal")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var appVersion: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "—"
        let build = info?["CFBundleVersion"] as? String ?? "—"
        return "\(version) (\(build))"
    }
}

// MARK: - Ringtone Picker

struct RingtonePickerView: View {
    @Binding var selectedRingtone: String

    var body: some View {
        List(ringtones) { tone in
            Button {
                selectedRingtone = tone.filename
                AudioManager.shared.previewSound(named: tone.filename)
            } label: {
                HStack {
                    Image(systemName: "waveform")
                        .foregroundStyle(AppConstants.Colors.primaryAccent)
                    Text(tone.name)
                        .foregroundStyle(.primary)
                    Spacer()
                    if tone.filename == selectedRingtone {
                        Image(systemName: "checkmark")
                            .fontWeight(.semibold)
                            .foregroundStyle(AppConstants.Colors.primaryAccent)
                    }
                }
            }
            .listRowBackground(Color.surface)
        }
        .onGround()
        .navigationTitle("Tono de alarma")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { AudioManager.shared.stopPreview() }
    }
}
