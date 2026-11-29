import Foundation

public enum Street: Int, Codable, Sendable, Comparable, CaseIterable {
    case preflop = 0
    case flop = 1
    case turn = 2
    case river = 3
    case showdown = 4

    public static func < (lhs: Street, rhs: Street) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    public var vietnameseName: String {
        switch self {
        case .preflop: "Preflop (Trước Flop)"
        case .flop: "Flop (3 lá chung)"
        case .turn: "Turn (Lá thứ 4)"
        case .river: "River (Lá thứ 5)"
        case .showdown: "Showdown (Ngửa bài)"
        }
    }

    public var shortName: String {
        switch self {
        case .preflop: "PREFLOP"
        case .flop: "FLOP"
        case .turn: "TURN"
        case .river: "RIVER"
        case .showdown: "SHOWDOWN"
        }
    }
}

/// Betting actions in No-Limit Texas Hold'em.
/// `.bet(amount)` and `.raise(to: totalStreetBet)` represent total street chips committed for `.raise(to:)`.
public enum PlayerAction: Codable, Sendable, Equatable, Hashable {
    case fold
    case check
    case call
    case bet(Int)
    case raise(to: Int)
    case allIn

    public var isAggressive: Bool {
        switch self {
        case .bet, .raise, .allIn: true
        case .fold, .check, .call: false
        }
    }

    public func shortLabel(callAmount: Int = 0) -> String {
        switch self {
        case .fold: "Fold"
        case .check: "Check"
        case .call: callAmount > 0 ? "Call $\(callAmount)" : "Call"
        case .bet(let amt): "Bet $\(amt)"
        case .raise(to: let total): "Raise $\(total)"
        case .allIn: "All-in"
        }
    }
}

public struct LegalActions: Sendable, Equatable {
    public let canFold: Bool
    public let canCheck: Bool
    public let callAmount: Int
    public let canBet: Bool
    public let canRaise: Bool
    public let minBetOrRaiseTo: Int
    public let maxBetOrRaiseTo: Int
    public let canReopenBetting: Bool

    public init(
        canFold: Bool,
        canCheck: Bool,
        callAmount: Int,
        canBet: Bool,
        canRaise: Bool,
        minBetOrRaiseTo: Int,
        maxBetOrRaiseTo: Int,
        canReopenBetting: Bool
    ) {
        self.canFold = canFold
        self.canCheck = canCheck
        self.callAmount = callAmount
        self.canBet = canBet
        self.canRaise = canRaise
        self.minBetOrRaiseTo = minBetOrRaiseTo
        self.maxBetOrRaiseTo = maxBetOrRaiseTo
        self.canReopenBetting = canReopenBetting
    }

    public var canIncreaseBet: Bool {
        (canBet || canRaise) && maxBetOrRaiseTo >= minBetOrRaiseTo
    }
}

public enum GradeRating: String, Codable, Sendable {
    case optimal = "Chuẩn GTO"
    case good = "Tốt"
    case inaccuracy = "Hơi lệch"
    case mistake = "Sai lầm"
    case blunder = "Mất EV nặng"

    public var badgeText: String { rawValue }
}

public struct DecisionGrade: Codable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public let street: Street
    public let rating: GradeRating
    public let chosenActionText: String
    public let recommendedActionText: String
    public let evLossBB: Double
    public let evLossVND: Int
    public let feedbackVietnamese: String

    public init(
        id: UUID = UUID(),
        street: Street,
        rating: GradeRating,
        chosenActionText: String,
        recommendedActionText: String,
        evLossBB: Double,
        evLossVND: Int,
        feedbackVietnamese: String
    ) {
        self.id = id
        self.street = street
        self.rating = rating
        self.chosenActionText = chosenActionText
        self.recommendedActionText = recommendedActionText
        self.evLossBB = evLossBB
        self.evLossVND = evLossVND
        self.feedbackVietnamese = feedbackVietnamese
    }
}

public struct ActionEvent: Identifiable, Codable, Sendable, Equatable {
    public let id: UUID
    public let street: Street
    public let seatIndex: Int
    public let playerName: String
    public let position: Position
    public let isHero: Bool
    public let action: PlayerAction
    public let displayText: String
    public let amountAdded: Int
    public let potAfter: Int
    public let coachGrade: DecisionGrade?

    public init(
        id: UUID = UUID(),
        street: Street,
        seatIndex: Int,
        playerName: String,
        position: Position,
        isHero: Bool,
        action: PlayerAction,
        displayText: String,
        amountAdded: Int,
        potAfter: Int,
        coachGrade: DecisionGrade? = nil
    ) {
        self.id = id
        self.street = street
        self.seatIndex = seatIndex
        self.playerName = playerName
        self.position = position
        self.isHero = isHero
        self.action = action
        self.displayText = displayText
        self.amountAdded = amountAdded
        self.potAfter = potAfter
        self.coachGrade = coachGrade
    }
}

public struct HandWinnerSummary: Codable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public let seatIndex: Int
    public let playerName: String
    public let position: Position
    public let amountWonChips: Int
    public let handDescription: String
    public let holeCards: [Card]

    public init(
        id: UUID = UUID(),
        seatIndex: Int,
        playerName: String,
        position: Position,
        amountWonChips: Int,
        handDescription: String,
        holeCards: [Card]
    ) {
        self.id = id
        self.seatIndex = seatIndex
        self.playerName = playerName
        self.position = position
        self.amountWonChips = amountWonChips
        self.handDescription = handDescription
        self.holeCards = holeCards
    }
}

public struct RevealedPlayerHand: Codable, Sendable, Equatable, Identifiable {
    public var id: Int { seatIndex }
    public let seatIndex: Int
    public let playerName: String
    public let position: Position
    public let archetype: BotArchetype?
    public let holeCards: [Card]
    public let handDescription: String

    public init(
        seatIndex: Int,
        playerName: String,
        position: Position,
        archetype: BotArchetype?,
        holeCards: [Card],
        handDescription: String
    ) {
        self.seatIndex = seatIndex
        self.playerName = playerName
        self.position = position
        self.archetype = archetype
        self.holeCards = holeCards
        self.handDescription = handDescription
    }
}

public struct HandRecord: Identifiable, Codable, Sendable, Equatable {
    public let id: UUID
    public let handNumber: Int
    public let timestamp: Date
    public let tableSize: TableSize
    public let heroPosition: Position
    public let heroCards: [Card]
    public let communityCards: [Card]
    public let totalPotChips: Int
    public let heroNetChips: Int
    public let winners: [HandWinnerSummary]
    public let revealedHands: [RevealedPlayerHand]
    public let actionLog: [ActionEvent]
    public let heroGrades: [DecisionGrade]
    public let summaryInsight: String

    public init(
        id: UUID = UUID(),
        handNumber: Int,
        timestamp: Date = Date(),
        tableSize: TableSize,
        heroPosition: Position,
        heroCards: [Card],
        communityCards: [Card],
        totalPotChips: Int,
        heroNetChips: Int,
        winners: [HandWinnerSummary],
        revealedHands: [RevealedPlayerHand],
        actionLog: [ActionEvent],
        heroGrades: [DecisionGrade],
        summaryInsight: String
    ) {
        self.id = id
        self.handNumber = handNumber
        self.timestamp = timestamp
        self.tableSize = tableSize
        self.heroPosition = heroPosition
        self.heroCards = heroCards
        self.communityCards = communityCards
        self.totalPotChips = totalPotChips
        self.heroNetChips = heroNetChips
        self.winners = winners
        self.revealedHands = revealedHands
        self.actionLog = actionLog
        self.heroGrades = heroGrades
        self.summaryInsight = summaryInsight
    }

    public var heroNetVND: Int {
        PokerCurrency.chipsToVND(heroNetChips)
    }
}
