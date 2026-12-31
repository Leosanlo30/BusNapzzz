//
//  SavePlaceView.swift
//  BusNap
//
//  Guardar un lugar: su nombre, su ícono y su color. Nada más.
//

import SwiftUI

struct SavePlaceView: View {
    @Bindable var viewModel: MapDashboardViewModel

    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var icon = "house.fill"
    @State private var color = TripColor.coral
    @State private var hasChosenColor = false

    /// Ícono y el nombre que propone, si aún no escribes uno.
    static let icons: [(symbol: String, label: String)] = [
        ("house.fill", String(localized: "Casa")),
        ("briefcase.fill", String(localized: "Trabajo")),
        ("graduationcap.fill", String(localized: "Escuela")),
        ("dumbbell.fill", String(localized: "Gimnasio")),
        ("bag.fill", String(localized: "Compras")),
        ("cross.fill", String(localized: "Médico")),
        ("star.fill", String(localized: "Otro")),
    ]

    private var saved: Destination? {
        viewModel.selectedDestination.flatMap { current in
            viewModel.savedFavorites.first { $0.isSamePlace(as: current) }
        }
    }

    var body: some View {
        Form {
            Group {
                if viewModel.canSaveFavorite {
                    Section("Nombre") {
                        TextField("Casa, Trabajo…", text: $name)
                            .submitLabel(.done)
                            .frame(minHeight: 36)
                    }
                    Section("Ícono") {
                        grid {
                            ForEach(Self.icons, id: \.symbol) { option in
                                choice(isSelected: icon == option.symbol, label: option.label,
                                       fill: icon == option.symbol ? color.color : Color.card) {
                                    Image(systemName: option.symbol)
                                        .foregroundStyle(icon == option.symbol ? .white : .primary)
                                } action: { choose(option) }
                            }
                        }
                    }
                    Section("Color") {
                        grid {
                            ForEach(TripColor.allCases) { option in
                                choice(isSelected: color == option, label: option.label, fill: option.color) {
                                    if color == option { Image(systemName: "checkmark").foregroundStyle(.white) }
                                } action: {
                                    color = option
                                    hasChosenColor = true
                                }
                            }
                        }
                    }
                } else {
                    // Tope de 5: se dice qué pasa y cómo hacer lugar.
                    Text("Ya tienes \(MapDashboardViewModel.maxFavorites) lugares. Borra uno para guardar este.")
                }
                if let saved {
                    Section {
                        Button("Borrar lugar", role: .destructive) {
                            viewModel.deleteFavorite(saved)
                            dismiss()
                        }
                    }
                }
            }
            .listRowBackground(Color.surface)
        }
        .onGround()
        .navigationTitle(saved == nil ? "Guardar lugar" : "Editar lugar")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if viewModel.canSaveFavorite {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar", action: save)
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .sensoryFeedback(.selection, trigger: icon)
        .sensoryFeedback(.selection, trigger: color)
        .onAppear(perform: load)
    }

    private func grid(@ViewBuilder content: () -> some View) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: Space.xs)], spacing: Space.m, content: content)
            .padding(.vertical, Space.s)
    }

    private func choice(isSelected: Bool, label: String, fill: Color, @ViewBuilder glyph: () -> some View,
                        action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ZStack {
                Circle().fill(fill)
                glyph().font(.body.weight(.semibold)).fixedGlyph()
            }
            .frame(width: 44, height: 44)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func load() {
        name = viewModel.destinationName
        icon = saved?.icon ?? Self.icons.first { option in !viewModel.savedFavorites.contains { $0.icon == option.symbol } }?.symbol
            ?? "star.fill"
        color = saved?.tripColor ?? .suggested(forIcon: icon)
        hasChosenColor = saved != nil
    }

    private func choose(_ option: (symbol: String, label: String)) {
        icon = option.symbol
        if !hasChosenColor { color = .suggested(forIcon: option.symbol) }
    }

    private func save() {
        viewModel.destinationName = name
        viewModel.confirmDestinationName()
        viewModel.saveFavorite(icon: icon)
        if let saved { viewModel.setColor(color, for: saved) }
        dismiss()
    }
}
