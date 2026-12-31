//
//  RouteBadge.swift
//  BusNap
//
//  El número de ruta en su color, como el letrero del camión.
//

import SwiftUI

struct RouteBadge: View {
    let route: TransitNetwork.Route
    var font: Font = .subheadline.weight(.heavy)

    var body: some View {
        Text(route.name)
            .font(font)
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .foregroundStyle(Color(routeHex: route.textColor))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color(routeHex: route.color), in: Capsule())
            .accessibilityLabel(["Ruta", "Route"].contains(where: route.name.hasPrefix) ? route.name : String(localized: "Ruta \(route.name)"))
    }
}
