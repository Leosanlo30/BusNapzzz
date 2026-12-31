//
//  TripWeekCard.swift
//  BusNap
//
//  "Tu semana" en Inicio: cuántos viajes cuidó BusNap y qué días. Al tocarla, tus boletos.
//

import SwiftUI

struct TripWeekCard: View {
    let week: TripWeek
    @State private var showsTickets = false

    var body: some View {
        Button { showsTickets = true } label: { card }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel([week.headline, week.detail, week.spokenDays].compactMap(\.self).joined(separator: ". "))
            .accessibilityHint("Ver boletos")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { showsTickets = true }
            .sheet(isPresented: $showsTickets) { TicketsSheet(trips: week.log) }
            #if DEBUG
            .onAppear { if DemoLaunch.mode == "tickets" { showsTickets = true } }
            #endif
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            HStack(spacing: Space.m) {
                BusNapMark(size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(week.headline)
                        .font(.title3.weight(.bold))
                    if let detail = week.detail {
                        Text(detail)
                            .font(.subheadline)
                            .foregroundStyle(Color.muted)
                    }
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 0) {
                ForEach(week.days) { day in
                    WeekDay(day: day).frame(maxWidth: .infinity)
                }
            }
            HStack {
                Text("Ver boletos")
                Spacer()
                Image(systemName: "chevron.right").imageScale(.small)
            }
            .font(.body.weight(.medium))
            .foregroundStyle(Color.link)
            .frame(minHeight: 28)
        }
        .padding(Space.l)
        .background(Color.surface, in: RoundedRectangle(cornerRadius: Radius.floating, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: Radius.floating, style: .continuous))
    }
}

/// Un día: en agua con sus viajes, o en gris si no hubo.
private struct WeekDay: View {
    let day: TripWeek.Day

    var body: some View {
        VStack(spacing: 6) {
            Circle()
                .fill(day.trips > 0 ? Color.choice : .card)
                .frame(width: 32, height: 32)
                .overlay {
                    if day.trips > 0 {
                        Text("\(day.trips)")
                            .font(.callout.weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(Color.onChoice)
                    }
                }
            Text(day.letter)
                .font(.footnote.weight(.medium))
                .foregroundStyle(Color.muted)
        }
        .fixedGlyph()
    }
}

#Preview {
    if let week = TripWeek([FinishedTrip(date: .now, minutes: 27), FinishedTrip(date: .now, minutes: 31)]) {
        TripWeekCard(week: week).padding()
    }
}
