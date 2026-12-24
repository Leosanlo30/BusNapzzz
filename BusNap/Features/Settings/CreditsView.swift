//
//  CreditsView.swift
//  BusNap
//
//  Créditos y avisos legales. La atribución de OpenStreetMap es obligatoria
//  por la licencia ODbL de los datos de paradas (ver LEGAL.md).
//

import SwiftUI

struct CreditsView: View {
    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text("© colaboradores de OpenStreetMap")
                        .font(.headline)
                    Text("Las paradas de Mérida, sus números de ruta y el mapa sin conexión provienen de OpenStreetMap y están disponibles bajo la licencia Open Database License (ODbL). Los datos incluidos en BusNap son una base derivada y se ofrecen bajo la misma licencia.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)

                link("Derechos de autor y licencia", url: "https://www.openstreetmap.org/copyright")
                link("Texto de la licencia ODbL", url: "https://opendatacommons.org/licenses/odbl/")
                link("Reportar un error en el mapa", url: "https://www.openstreetmap.org/fixthemap")
            } header: {
                Text("Paradas y mapa sin conexión")
            }

            Section {
                Text("Con internet, el mapa, la búsqueda de lugares y los tiempos estimados usan Mapas de Apple. Sus avisos legales están en el enlace «Legal» del mapa.")
                    .font(.subheadline)
            } header: {
                Text("Mapas")
            }

            Section {
                Text("BusNap es una app independiente. No está afiliada ni respaldada por el Gobierno de Yucatán ni por el sistema Va y Ven.")
                    .font(.subheadline)
            } header: {
                Text("App independiente")
            }

            Section {
                Text("Las paradas las mantiene una comunidad y pueden no estar actualizadas. BusNap es una ayuda: no garantiza que te despierte a tiempo en todos los casos. Si pierde el GPS, te lo dice y suena un aviso de respaldo.")
                    .font(.subheadline)
            } header: {
                Text("Precisión")
            }
        }
        .navigationTitle("Créditos y avisos")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func link(_ title: String, url: String) -> some View {
        Link(destination: URL(string: url)!) {
            HStack {
                Text(title)
                Spacer()
                Image(systemName: "arrow.up.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
        }
    }
}

#Preview {
    NavigationStack { CreditsView() }
}
