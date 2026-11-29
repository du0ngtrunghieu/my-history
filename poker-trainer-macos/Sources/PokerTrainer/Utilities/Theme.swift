import SwiftUI
import PokerCore

enum CasinoTheme {
    static let background = Color(red: 0.043, green: 0.063, blue: 0.078)        // #0B1014
    static let surface = Color(red: 0.078, green: 0.106, blue: 0.133)           // #141B22
    static let surfaceElevated = Color(red: 0.110, green: 0.145, blue: 0.180)   // #1C252E
    static let feltCenter = Color(red: 0.063, green: 0.302, blue: 0.216)        // #104D37
    static let feltEdge = Color(red: 0.027, green: 0.169, blue: 0.122)          // #072B1F
    static let railDark = Color(red: 0.141, green: 0.102, blue: 0.078)          // #241A14
    static let gold = Color(red: 0.851, green: 0.694, blue: 0.373)              // #D9B15F
    static let goldSoft = Color(red: 0.851, green: 0.694, blue: 0.373).opacity(0.22)
    static let emerald = Color(red: 0.180, green: 0.780, blue: 0.490)
    static let danger = Color(red: 0.900, green: 0.300, blue: 0.320)
    static let warning = Color(red: 0.950, green: 0.660, blue: 0.220)
    static let infoBlue = Color(red: 0.260, green: 0.620, blue: 0.960)
    static let textPrimary = Color.white
    static let textSecondary = Color(white: 0.72)
    static let textMuted = Color(white: 0.50)

    static func suitColor(_ suit: Suit, fourColorDeck: Bool) -> Color {
        if fourColorDeck {
            switch suit {
            case .spades: return Color(red: 0.10, green: 0.11, blue: 0.14)
            case .hearts: return Color(red: 0.85, green: 0.18, blue: 0.24)
            case .diamonds: return Color(red: 0.12, green: 0.44, blue: 0.92)
            case .clubs: return Color(red: 0.10, green: 0.56, blue: 0.29)
            }
        } else {
            switch suit {
            case .hearts, .diamonds: return Color(red: 0.85, green: 0.18, blue: 0.24)
            case .spades, .clubs: return Color(red: 0.10, green: 0.11, blue: 0.14)
            }
        }
    }

    static func archetypeColor(_ archetype: BotArchetype) -> Color {
        switch archetype {
        case .gtoShark: Color(red: 0.28, green: 0.66, blue: 0.98)
        case .tag: Color(red: 0.22, green: 0.76, blue: 0.52)
        case .lag: Color(red: 0.95, green: 0.55, blue: 0.20)
        case .callingStation: Color(red: 0.88, green: 0.72, blue: 0.22)
        case .nit: Color(red: 0.62, green: 0.66, blue: 0.74)
        case .tricky: Color(red: 0.72, green: 0.44, blue: 0.94)
        }
    }

    static func gradeColor(_ rating: GradeRating) -> Color {
        switch rating {
        case .optimal: emerald
        case .good: infoBlue
        case .inaccuracy: warning
        case .mistake: Color(red: 0.96, green: 0.44, blue: 0.20)
        case .blunder: danger
        }
    }

    static func actionBadgeColor(_ kind: ActionDisplay.Kind) -> Color {
        switch kind {
        case .fold: Color(white: 0.32)
        case .check: Color(red: 0.22, green: 0.48, blue: 0.66)
        case .call: Color(red: 0.18, green: 0.60, blue: 0.40)
        case .bet, .raise: Color(red: 0.86, green: 0.54, blue: 0.16)
        case .allIn: Color(red: 0.84, green: 0.22, blue: 0.26)
        case .smallBlind, .bigBlind: Color(white: 0.28)
        }
    }
}
