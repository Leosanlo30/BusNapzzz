//
//  BusNapMark.swift
//  BusNap
//
//  El logo dentro de la app: el frente del autobús con la luna en el parabrisas,
//  igual que en el ícono. Firma lo que hizo BusNap; no es un botón.
//

import SwiftUI

struct BusNapMark: View {
    var size: CGFloat = 40

    var body: some View {
        Image(.busNapFront)
            .resizable()
            .frame(width: size, height: size)
            .background(Color.brand, in: RoundedRectangle(cornerRadius: size * 0.225, style: .continuous))
            .accessibilityHidden(true)
    }
}

#Preview {
    HStack { BusNapMark(size: 28); BusNapMark(size: 44); BusNapMark(size: 84) }.padding()
}
