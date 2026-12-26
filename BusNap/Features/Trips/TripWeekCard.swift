//
//  TripWeekCard.swift
//  BusNap
//
//  "Tu semana" en Inicio: cuántos viajes cuidó BusNap y qué días.
//

import SwiftUI

struct TripWeekCard: View {
    let week: TripWeek

    var body: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            HStack(spacing: Space.m) {
                BusNapMark(size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(week.headline)
                        .font(.title3.weight(.bold))
                    if let detail = week.detail {
                        Text(detail)
                            .font(.subheadline)
                            .foregroundStyle(Look.isNew ? Color.muted : .white.opacity(0.8))
                    }
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 0) {
                ForEach(week.days) { day in
                    DayMoon(day: day).frame(maxWidth: .infinity)
                }
            }
        }
        .foregroundStyle(Look.isNew ? Color.primary : .white)
        .padding(Space.l)
        .background(LinearGradient(colors: Look.isNew ? [.surface] : [.nightMid, .night], startPoint: .top, endPoint: .bottom),
                    in: RoundedRectangle(cornerRadius: Radius.floating, style: .continuous))
        .modifier(DarkCard(isOn: !Look.isNew))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([week.headline, week.detail, week.spokenDays].compactMap(\.self).joined(separator: ". "))
    }
}

private struct DarkCard: ViewModifier {
    let isOn: Bool
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View { content.environment(\.colorScheme, isOn ? .dark : scheme) }
}

/// Un día: luna llena con sus viajes, o apagada si no hubo.
private struct DayMoon: View {
    let day: TripWeek.Day

    var body: some View {
        VStack(spacing: 6) {
            Circle()
                .fill(day.trips > 0 ? Look.isNew ? Color.choice : .moonCream : Look.isNew ? Color.card : .white.opacity(0.1))
                .frame(width: 32, height: 32)
                .overlay {
                    if day.trips > 0 {
                        Text("\(day.trips)")
                            .font(.callout.weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(Look.isNew ? Color.onChoice : .night)
                    }
                }
            Text(day.letter)
                .font(.footnote.weight(.medium))
                .foregroundStyle(Look.isNew ? Color.muted : .white.opacity(0.8))
        }
        .fixedGlyph()
    }
}

#Preview {
    if let week = TripWeek([FinishedTrip(date: .now, minutes: 27), FinishedTrip(date: .now, minutes: 31)]) {
        TripWeekCard(week: week).padding()
    }
}
