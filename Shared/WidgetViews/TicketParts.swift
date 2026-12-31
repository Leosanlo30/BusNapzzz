//
//  TicketParts.swift
//  BusNap
//
//  Lo impreso del boleto: la cifra y el letrero de cada ruta. Lo usan el boleto
//  de la app y el que asoma en la pantalla de bloqueo.
//

import SwiftUI

extension Font {
    enum TicketWeight: String { case bold = "AvenirNext-Bold", demiBold = "AvenirNext-DemiBold" }

    /// La letra impresa del boleto. Viene con iOS y crece con Dynamic Type.
    static func ticket(_ size: CGFloat, weight: TicketWeight = .bold, relativeTo style: TextStyle) -> Font {
        .custom(weight.rawValue, size: size, relativeTo: style)
    }
}

/// Cuánto viajaste, en la parte del cielo que se queda pareja.
struct TicketFigure: View {
    let ticket: TripTicket
    var number: CGFloat = 54
    var unit: CGFloat = 22
    /// Dónde empieza, desde la esquina del vidrio.
    var inset = CGSize(width: 14, height: 2)

    var body: some View {
        GeometryReader { proxy in
            Text(Self.text(ticket.duration, number: number, unit: unit))
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                // Nunca pasa del cielo oscuro: con horas, se encoge.
                .frame(maxWidth: proxy.size.width * 0.43, alignment: .leading)
                .padding(.leading, inset.width)
                .padding(.top, inset.height)
        }
        .foregroundStyle(ticket.sky == .day ? Color.night : Color.paper)
    }

    /// "27 min": el número manda y la unidad lo acompaña.
    static func text(_ duration: String, number: CGFloat = 54, unit: CGFloat = 22) -> AttributedString {
        duration.split(separator: " ").enumerated().reduce(into: AttributedString()) { text, part in
            let isUnit = part.element.allSatisfy(\.isLetter)
            var run = AttributedString((part.offset == 0 ? "" : " ") + part.element)
            run.font = .ticket(isUnit ? unit : number, relativeTo: .largeTitle)
            // El espacio va del tamaño de la unidad: junto a su número.
            if part.offset > 0 {
                let space = run.startIndex..<run.index(afterCharacter: run.startIndex)
                run[space].font = .ticket(isUnit ? (unit * 0.64).rounded() : unit, relativeTo: .largeTitle)
            }
            text += run
        }
    }
}

/// Con cambio de camión, un letrero por ruta, en orden.
struct TicketSigns: View {
    let ticket: TripTicket
    var size: CGFloat = 18

    var body: some View {
        HStack(spacing: 4) {
            if ticket.routes.isEmpty {
                TicketSign(name: ticket.fallbackTitle, ink: .white, fill: .cenote, size: size)
            }
            ForEach(Array(ticket.routes.enumerated()), id: \.offset) { _, route in
                TicketSign(name: route.name, ink: Color(routeHex: route.textColor), fill: Color(routeHex: route.color), size: size)
            }
        }
    }
}

struct TicketSign: View {
    let name: String
    let ink: Color
    let fill: Color
    var size: CGFloat = 18

    var body: some View {
        Text(name)
            .font(.ticket(size, relativeTo: .headline))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .foregroundStyle(ink)
            .padding(.horizontal, (size * 0.44).rounded())
            .background(fill, in: RoundedRectangle(cornerRadius: (size * 0.28).rounded(), style: .continuous))
    }
}
