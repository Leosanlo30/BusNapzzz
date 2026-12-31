//
//  TicketsSheet.swift
//  BusNap
//
//  "Tus boletos": los viajes de "Tu semana", del más nuevo al más viejo.
//

import SwiftUI

struct TicketsSheet: View {
    let trips: [FinishedTrip]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: Space.l) {
                    ForEach(trips, id: \.date) { trip in
                        TripTicketView(ticket: TripTicket(trip: trip))
                    }
                }
                .frame(maxWidth: 420)
                .frame(maxWidth: .infinity)
                .padding(Space.l)
            }
            .background(Color.ground)
            .navigationTitle("Tus boletos")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Listo") { dismiss() }
                }
            }
        }
        .tint(.link)
        .presentationDragIndicator(.visible)
    }
}
