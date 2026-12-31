//
//  TicketStub.swift
//  BusNap
//
//  La ventana de tu boleto, chica: asoma en la pantalla de bloqueo al llegar. La
//  ruta y el lugar ya están en el bloque del que sale.
//

import SwiftUI

struct TicketStub: View {
    let ticket: TripTicket

    static let width: CGFloat = 172

    var body: some View {
        let glass = RoundedRectangle(cornerRadius: 9, style: .continuous)
        let paper = UnevenRoundedRectangle(topLeadingRadius: 17, topTrailingRadius: 17, style: .continuous)
        TicketWindow(routes: ticket.routes.map { Color(routeHex: $0.color) }, sky: ticket.sky)
            .overlay(alignment: .topLeading) {
                TicketFigure(ticket: ticket, number: 29, unit: 13, inset: CGSize(width: 9, height: 0))
            }
            .clipShape(glass)
            .overlay { glass.strokeBorder(Color.moonlight.opacity(0.55), lineWidth: 1) }
            .padding(4)
            .background(Color.night, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            .padding([.horizontal, .top], 5)
            .padding(.bottom, 30)
            .frame(width: Self.width)
            .background(Color.paper, in: paper)
            // De día, la orilla separa el papel del blanco de la tarjeta.
            .overlay { paper.strokeBorder(Color.night.opacity(0.16), lineWidth: 1) }
            // Es un impreso chico: su letra no crece.
            .dynamicTypeSize(.large)
    }
}
