//
//  ClockTime.swift
//  BusNap
//
//  La hora como la escribe el iPhone, sin "a.m." ni "p.m.": "5:05" o "17:05".
//

import Foundation

nonisolated extension Date {
    /// Quitar "a.m." con `.defaultDigits(amPM: .omitted)` deja "05:05" en inglés de
    /// Estados Unidos; aquí se escribe la hora completa y se le quita esa parte.
    func clockTime(locale: Locale = .current) -> String {
        var text = formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: locale).attributed)
        for run in text.runs.reversed() where run.dateField == .amPM { text.removeSubrange(run.range) }
        return String(text.characters).trimmingCharacters(in: .whitespaces)
    }
}
