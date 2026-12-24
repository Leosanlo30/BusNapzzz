//
//  RouteTagView.swift
//  BusNap
//
//  El número de ruta en su color, como el letrero del camión. Lo usan la app,
//  la Live Activity y el widget.
//

import SwiftUI

extension Color {
    /// "A41000" → color. Si el texto no es un color, gris.
    init(routeHex hex: String) {
        let value = UInt32(hex.trimmingCharacters(in: CharacterSet(charactersIn: "# ")), radix: 16) ?? 0x8E8E93
        self.init(red: Double((value >> 16) & 0xFF) / 255,
                  green: Double((value >> 8) & 0xFF) / 255,
                  blue: Double(value & 0xFF) / 255)
    }
}

struct RouteTagView: View {
    let route: RouteTag
    var font: Font = .subheadline.weight(.heavy)

    var body: some View {
        Text(route.name)
            .font(font)
            .monospacedDigit()
            .lineLimit(1)
            .fixedSize()
            .foregroundStyle(Color(routeHex: route.textColor))
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Color(routeHex: route.color), in: Capsule())
            .accessibilityLabel("Ruta \(route.name)")
    }
}
