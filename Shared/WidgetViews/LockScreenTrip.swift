//
//  LockScreenTrip.swift
//  BusNap
//
//  B8: la Live Activity en la pantalla de bloqueo. Es una sola tarjeta durante
//  todo el viaje: arriba qué pasa, en medio tu camino y abajo tu ruta. Nada cambia
//  de lugar; en camino avanza el camión, al sonar se enciende la campana y al
//  llegar sale tu boleto del bloque, como de la ranura de la app.
//

import SwiftUI

struct LockScreenTrip: View {
    let place: String
    let state: TripActivityAttributes.ContentState

    @Environment(\.dynamicTypeSize) private var typeSize

    /// Entre el bloque y la orilla.
    private static let margin: CGFloat = 7

    /// iOS corta la tarjeta a los 160 pt: con letra muy grande, el dibujo y la hora ceden su lugar.
    private var isLargeType: Bool { typeSize >= .xxLarge }

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 2) {
                title
                if !isLargeType {
                    TripLine(state: state, tint: RouteTones(route).line.color)
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 12)
            .overlay(alignment: .topTrailing) { ticket }
            block
                .padding(Self.margin)
                // Mientras sale, el boleto no asoma por debajo del bloque.
                .background(alignment: .bottom) { Color.notice.frame(height: RouteBlock.height / 2) }
                .zIndex(1)
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .accessibilityElement(children: .combine)
    }

    private var title: some View {
        Text(state.title)
            .font((isLargeType ? Font.title2 : .title).weight(.bold))
            .tracking(-0.5)
            .lineLimit(isLargeType ? 2 : 1)
            .minimumScaleFactor(0.7)
            .foregroundStyle(Color(uiColor: .label))
            // En camino gira el número; de un momento a otro, la frase entera se funde.
            .contentTransition(state.phase == .riding ? .numericText() : .opacity)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Tu ruta

    /// Al llegar, la última que tomaste.
    private var route: RouteTag? { state.route ?? state.ticket?.routes?.last }

    /// Al cambiar de camión lo importante es cuál tomas: ya lo dice el texto, y dos números confunden.
    private var changesBus: Bool { state.phase == .alarm && state.stopsText != nil }

    /// Con letra muy grande solo cabe un renglón: si se pierde el GPS, eso es lo que importa.
    private var blockTitle: String {
        if isLargeType, state.isGPSLost, let detail = state.detail { return detail }
        return changesBus ? state.stopsText ?? place : place
    }

    private var block: some View {
        RouteBlock(route: route,
                   showsSign: !changesBus,
                   title: blockTitle,
                   detail: isLargeType ? nil : state.detail,
                   warns: state.isGPSLost,
                   time: changesBus || isLargeType ? nil : state.phase == .arrived ? state.ticket?.date : state.arriveAt,
                   hasArrived: state.phase == .arrived)
    }

    // MARK: - Tu boleto

    /// Sale del bloque y lo que falta queda detrás de él. Con letra muy grande no se imprime, igual que en la app.
    private var ticket: some View {
        ZStack(alignment: .top) {
            if state.phase == .arrived, !isLargeType, let trip = state.ticket {
                TicketStub(ticket: TripTicket(trip: trip))
                    .fixedSize()
                    .transition(.move(edge: .bottom))
                    .accessibilityHidden(true)
            }
        }
        .frame(width: TicketStub.width, alignment: .top)
        .frame(maxHeight: .infinity, alignment: .top)
        .padding(.top, 12)
        // Hasta detrás del bloque, sin asomar por debajo de él.
        .padding(.bottom, -Self.margin * 3)
        .clipped()
        .padding(.trailing, 18)
    }
}
