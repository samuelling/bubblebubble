import SwiftUI

/// Shared state between the SwiftUI controls and the AR controller.
final class Studio: ObservableObject {
    enum Phase {
        case finding   // Step 1: looking for a surface
        case ready     // Step 2: waiting for a tap on the corner
        case drawing   // the circles are going down
    }

    @Published var phase: Phase = .finding
    /// Slider position, 0...1. Mapped exponentially to 0.25x ... 8x pencil speed.
    @Published var pace: Double = 0.4
    @Published var paused = false
    @Published var chalk = false
    @Published var count = 0
    @Published var finished = false
    @Published var controlsVisible = true
    @Published var message: String?

    /// Set by the AR controller.
    var startOver: () -> Void = {}

    var paceMultiplier: Float {
        Float(0.25 * pow(32.0, pace))
    }
}
