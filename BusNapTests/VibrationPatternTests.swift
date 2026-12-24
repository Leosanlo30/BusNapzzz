//
//  VibrationPatternTests.swift
//  BusNap
//
//  La alarma tiene que sentirse en el bolsillo de alguien dormido: vibraciones
//  largas, casi continuas, sin silencios que parezcan el final.
//

import Testing
@testable import BusNap

@MainActor
struct VibrationPatternTests {

    @Test func alarmHasLongPulses() {
        // Un pulso de una sola ráfaga (~0.4 s) se siente como un toque, no como una alarma.
        let longestPulse = VibrationPattern.alarm.steps.map(\.vibratingTime).max() ?? .zero
        #expect(longestPulse >= .milliseconds(1200))
    }

    @Test func alarmVibratesMostOfEachCycle() {
        let pattern = VibrationPattern.alarm
        #expect(pattern.vibratingTime * 10 >= pattern.cycleDuration * 7)
    }

    @Test func alarmNeverPausesLongEnoughToFeelFinished() {
        let longestPause = VibrationPattern.alarm.steps.map(\.pause).max() ?? .zero
        #expect(longestPause <= .seconds(1))
    }

    @Test func alarmRepeatsUntilStopped() {
        #expect(VibrationPattern.alarm.repeats)
    }

    @Test func nudgeIsTwoShortTapsThatDoNotRepeat() {
        // "Pide tu parada" con el teléfono en la mano: un aviso, no una alarma.
        let nudge = VibrationPattern.nudge
        #expect(!nudge.repeats)
        #expect(nudge.steps.reduce(0) { $0 + $1.bursts } == 2)
        #expect(nudge.cycleDuration <= .milliseconds(1500))
    }

    @Test func previewPlaysOnePulseOfTheAlarm() {
        // Al probar la alarma en Ajustes se siente lo mismo que sonará de verdad.
        let preview = VibrationPattern.preview
        #expect(!preview.repeats)
        #expect(preview.steps.first == VibrationPattern.alarm.steps.first)
    }
}
