//
//  Destination+TripColor.swift
//  BusNap
//

import SwiftUI

extension Destination {
    var tripColor: TripColor {
        color.flatMap(TripColor.init) ?? .suggested(forIcon: icon)
    }
}
