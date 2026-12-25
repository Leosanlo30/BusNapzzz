//
//  AppConstants.swift
//  BusNap
//
//  Created by Leonardo Ariel San Martin Lopez  on 08/07/26.
//

import SwiftUI

enum AppConstants {
    
    enum Colors {
        
        static let primaryAccent = Color.link
        
        static let background = Color(UIColor.systemBackground)
        static let secondaryBackground = Color(UIColor.secondarySystemBackground)
        
        static let primaryText = Color.primary
        static let secondaryText = Color.secondary

        static let success = Color.safe
        static let warning = Color.danger
        static let destructive = Color.danger
        
    }
    
    enum Layout {
        
        static let cornerRadius: CGFloat = 16.0
        static let standardPadding: CGFloat = 16.0
        static let buttonHeight: CGFloat = 56.0
        static let smallButtonHeight: CGFloat = 44.0
        
    }
    
}

/// Espacios de la app, en múltiplos de 4. Dentro de un grupo, `xs` y `s`;
/// entre grupos, `l` o más: la distancia dice qué va junto.
enum Space {
    static let xs: CGFloat = 4
    static let s: CGFloat = 8
    static let m: CGFloat = 12
    static let l: CGFloat = 16
    static let xl: CGFloat = 24
    static let xxl: CGFloat = 32
}

/// Tres esquinas. Lo que va dentro de otra pieza usa la anterior; los botones son cápsulas.
enum Radius {
    static let control: CGFloat = 12
    static let card: CGFloat = 16
    static let floating: CGFloat = 24
}
