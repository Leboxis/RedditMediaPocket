import SwiftUI
import MediaCore

extension LogLevel {
    var tint: Color {
        switch self {
        case .info: return DS.onSurfaceMuted
        case .reseau: return DS.accentEmphasis
        case .kdrive: return DS.calmSage
        case .erreur: return DS.calmRose
        }
    }
}
