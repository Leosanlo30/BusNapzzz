//
//  TripTicketView.swift
//  BusNap
//
//  El boleto en papel, con forma de ventana de camión: el cielo de la hora en
//  que llegaste y cuánto viajaste; abajo, de dónde a dónde, tu ruta y el día.
//  Es papel: igual de día y de noche.
//

import SwiftUI

struct TripTicketView: View {
    let ticket: TripTicket
    /// Recién impreso sigue dentro de la ranura: ese lado va recto.
    var isInSlot = false

    private static let radius: CGFloat = 26
    /// El papel que se ve alrededor de la ventana.
    private static let margin: CGFloat = 7

    var body: some View {
        VStack(spacing: 0) {
            window
                .padding([.horizontal, .top], Self.margin)
            VStack(alignment: .leading, spacing: Space.m) {
                sill
                milestoneRow
            }
            .padding(.horizontal, 18)
            .padding(.top, Space.m)
            .padding(.bottom, isInSlot ? 14 : 18)
        }
        .foregroundStyle(Color.night)
        .background(Color.paper)
        .clipShape(UnevenRoundedRectangle(topLeadingRadius: Self.radius,
                                          bottomLeadingRadius: isInSlot ? 0 : Self.radius,
                                          bottomTrailingRadius: isInSlot ? 0 : Self.radius,
                                          topTrailingRadius: Self.radius, style: .continuous))
        .compositingGroup()
        .shadow(color: Color.night.opacity(0.22), radius: 7, y: 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(ticket.spoken)
    }

    // MARK: - Ventana

    private var window: some View {
        let rubber: CGFloat = 7
        let glass = RoundedRectangle(cornerRadius: Self.radius - Self.margin - rubber + 3, style: .continuous)
        return TicketWindow(routes: ticket.routes.map { Color(routeHex: $0.color) }, sky: ticket.sky)
            .overlay(alignment: .topLeading) {
                TicketFigure(ticket: ticket)
                    // Ya es enorme: más grande, taparía el sol.
                    .dynamicTypeSize(...DynamicTypeSize.xLarge)
            }
            .clipShape(glass)
            .overlay { glass.strokeBorder(Color.moonlight.opacity(0.55), lineWidth: 1) }
            .padding(rubber)
            .background(Color.night, in: RoundedRectangle(cornerRadius: Self.radius - Self.margin + 3, style: .continuous))
    }

    // MARK: - Repisa

    /// Las paradas solo se ven al llegar; en "Tus boletos", ruta y día en un renglón.
    /// Un nombre largo o una letra grande no se cortan: bajan a su propio renglón.
    private var sill: some View {
        ViewThatFits(in: .horizontal) {
            if hasStops {
                HStack(alignment: .top, spacing: Space.m) {
                    stops
                    Spacer(minLength: 0)
                    VStack(alignment: .trailing, spacing: 2) {
                        TicketSigns(ticket: ticket)
                        day
                    }
                }
            }
            VStack(alignment: .leading, spacing: Space.s) {
                stops.frame(minWidth: 0, idealWidth: 0, maxWidth: .infinity, alignment: .leading)
                HStack(spacing: Space.m) {
                    TicketSigns(ticket: ticket)
                    Spacer(minLength: 0)
                    day
                }
            }
            VStack(alignment: .leading, spacing: Space.s) {
                stops
                TicketSigns(ticket: ticket)
                day
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var hasStops: Bool { ticket.board != nil || ticket.alight != nil }

    @ViewBuilder
    private var stops: some View {
        if hasStops {
            VStack(alignment: .leading, spacing: 2) {
                if let board = ticket.board { stop(board) }
                if let alight = ticket.alight { stop(alight) }
            }
        }
    }

    private func stop(_ name: String) -> some View {
        Text(name)
            .font(.ticket(16, relativeTo: .callout))
            .lineLimit(1)
            .minimumScaleFactor(0.75)
    }

    private var day: some View {
        Text(ticket.day)
            .font(.ticket(13, weight: .demiBold, relativeTo: .footnote))
            .foregroundStyle(Color.night.opacity(0.7))
            .lineLimit(1)
    }

    // MARK: - Hito

    @ViewBuilder
    private var milestoneRow: some View {
        if let milestone = ticket.milestone {
            Rectangle()
                .fill(Color.night.opacity(0.2))
                .frame(height: 1)
            Text(CalmMinutes.milestoneTitle(milestone))
                .font(.ticket(16, relativeTo: .callout))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - Impresora

/// El boleto sale de la ranura en tres tirones, como el de la máquina del camión.
/// Con "Reducir movimiento" solo aparece, y sin tirones tampoco hay sonido.
struct TicketPrinter: View {
    let ticket: TripTicket
    /// Con el primer tirón: el sonido dura los tres.
    var onPrint: () -> Void = {}

    /// Lo que asoma el papel dentro de la hoja.
    static let slotDepth: CGFloat = 14
    private static let margin: CGFloat = 12
    /// Los tres tirones: a qué hora empieza cada uno, cuánto dura y hasta dónde sale el papel.
    /// `ticket.caf` lleva el mismo ritmo (`Data/build_sounds.py`): si uno cambia, cambia el otro.
    static let pulls: [(at: Double, duration: Double, printed: CGFloat)] = [(0.50, 0.2, 0.36), (0.78, 0.2, 0.7), (1.06, 0.28, 1)]

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var printed: CGFloat = 0
    @State private var printing: Task<Void, Never>?

    var body: some View {
        TripTicketView(ticket: ticket, isInSlot: true)
            // Nunca se encoge para caber: el cielo cede el lugar.
            .fixedSize(horizontal: false, vertical: true)
            // Al llegar comparte pantalla con la pregunta y "Listo"; en "Tus boletos" crece sin tope.
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .padding(.horizontal, Self.margin)
            .padding(.top, Self.margin)
            .visualEffect { [printed, reduceMotion] content, proxy in
                content.offset(y: reduceMotion ? 0 : proxy.size.height * (1 - printed))
            }
            .opacity(reduceMotion ? printed : 1)
            .clipped()
            .overlay(alignment: .bottom) {
                Capsule()
                    .fill(Color.night)
                    .frame(height: 5)
                    .offset(y: 2.5)
                    .accessibilityHidden(true)
            }
            .onAppear(perform: start)
            .onDisappear { printing?.cancel() }
    }

    private func start() {
        // La hoja tarda 0.45 s en subir; el papel sale cuando ya está quieta.
        printing = Choreography.play(reduceMotion
            ? [.init(at: 0.3, .easeInOut(duration: 0.3)) { printed = 1 }]
            : Self.pulls.map { pull in
                .init(at: pull.at, .easeOut(duration: pull.duration)) {
                    if printed == 0 { onPrint() }
                    printed = pull.printed
                }
            })
    }
}

#Preview {
    let routes = [RouteTag(name: "R64", color: "BF3A3C", textColor: "FFFFFF")]
    let trip = FinishedTrip(date: .now, minutes: 27, routes: routes)
    VStack(spacing: Space.l) {
        TripTicketView(ticket: TripTicket(trip: trip, board: "TAME 68", alight: "Walmart Paseo de Montejo"))
        TripTicketView(ticket: TripTicket(trip: trip, milestone: 300))
        TripTicketView(ticket: TripTicket(trip: FinishedTrip(date: .now, minutes: 72)))
    }
    .padding()
}
