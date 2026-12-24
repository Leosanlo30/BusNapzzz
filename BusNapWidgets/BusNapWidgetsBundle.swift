//
//  BusNapWidgetsBundle.swift
//  BusNapWidgets
//
//  B8 Live Activity, B21 widget "Avísame en Casa" y B12 control del Centro de Control.
//

import SwiftUI
import WidgetKit

@main
struct BusNapWidgetsBundle: WidgetBundle {
    var body: some Widget {
        TripLiveActivity()
        TripsWidget()
        if #available(iOS 18.0, *) {
            StartTripControl()
        }
    }
}
