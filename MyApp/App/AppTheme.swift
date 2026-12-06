import SwiftUI

enum AppTheme {
    enum Brand {
        static let ink = Color(red: 0.07, green: 0.10, blue: 0.12)
        static let panel = Color(red: 0.10, green: 0.14, blue: 0.16)
        static let electricBlue = Color(red: 0.10, green: 0.55, blue: 1.00)
        static let amber = Color(red: 1.00, green: 0.66, blue: 0.16)
        static let coolText = Color(red: 0.72, green: 0.80, blue: 0.82)
    }

    enum Spacing {
        static let small: CGFloat = 4
        static let medium: CGFloat = 8
        static let regular: CGFloat = 12
        static let large: CGFloat = 16
        static let extraLarge: CGFloat = 24
    }

    enum CornerRadius {
        static let small: CGFloat = 8
        static let medium: CGFloat = 12
        static let large: CGFloat = 16
    }

    enum CategoryColor {
        static let ohmLaw = Color.blue
        static let power = Color.orange
        static let cableSection = Color.green
        static let circuitVerification = Color.teal
        static let voltageDrop = Color.purple
        static let compensation = Color.red
        static let transformer = Color.brown
        static let grounding = Color.teal
        static let unitConverter = Color.indigo
        static let shortCircuit = Color.red
        static let motorCalc = Color.cyan
        static let lighting = Color.yellow
        static let energyConsumption = Color.pink
        static let cableAmpacity = Color.gray
        static let breakerSelection = Color(.systemOrange)
        static let formulaReference = Color.mint
    }
}
