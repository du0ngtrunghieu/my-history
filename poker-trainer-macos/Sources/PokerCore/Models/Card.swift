import Foundation

/// Playing card suit ordered alphabetically (`clubs` < `diamonds` < `hearts` < `spades`).
public enum Suit: UInt8, CaseIterable, Codable, Sendable, Comparable, Hashable {
    case clubs = 0
    case diamonds = 1
    case hearts = 2
    case spades = 3

    public static func < (lhs: Suit, rhs: Suit) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    public var symbol: String {
        switch self {
        case .clubs: "♣"
        case .diamonds: "♦"
        case .hearts: "♥"
        case .spades: "♠"
        }
    }

    public var letter: String {
        switch self {
        case .clubs: "c"
        case .diamonds: "d"
        case .hearts: "h"
        case .spades: "s"
        }
    }

    public var vietnameseName: String {
        switch self {
        case .clubs: "Chuồn"
        case .diamonds: "Rô"
        case .hearts: "Cơ"
        case .spades: "Bích"
        }
    }

    public var isRed: Bool {
        self == .hearts || self == .diamonds
    }
}

/// Playing card rank from 2 up to Ace (14).
public enum Rank: UInt8, CaseIterable, Codable, Sendable, Comparable, Hashable {
    case two = 2
    case three = 3
    case four = 4
    case five = 5
    case six = 6
    case seven = 7
    case eight = 8
    case nine = 9
    case ten = 10
    case jack = 11
    case queen = 12
    case king = 13
    case ace = 14

    public static func < (lhs: Rank, rhs: Rank) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    /// Zero-based index `0...12` where `0 = 2`, `12 = A`.
    public var bitIndex: Int {
        Int(rawValue - 2)
    }

    public var symbol: String {
        switch self {
        case .two: "2"
        case .three: "3"
        case .four: "4"
        case .five: "5"
        case .six: "6"
        case .seven: "7"
        case .eight: "8"
        case .nine: "9"
        case .ten: "T"
        case .jack: "J"
        case .queen: "Q"
        case .king: "K"
        case .ace: "A"
        }
    }

    public var displayFace: String {
        self == .ten ? "10" : symbol
    }

    public var vietnameseName: String {
        switch self {
        case .ace: "Át"
        case .king: "Già (K)"
        case .queen: "Đầm (Q)"
        case .jack: "Bồi (J)"
        default: displayFace
        }
    }

    public static func from(symbol: Character) -> Rank? {
        switch symbol.uppercased() {
        case "2": .two
        case "3": .three
        case "4": .four
        case "5": .five
        case "6": .six
        case "7": .seven
        case "8": .eight
        case "9": .nine
        case "T": .ten
        case "J": .jack
        case "Q": .queen
        case "K": .king
        case "A": .ace
        default: nil
        }
    }
}

/// Compact 1-byte card representation (`id` in `0..<52`).
public struct Card: Codable, Sendable, Equatable, Hashable, Comparable, Identifiable {
    public let id: UInt8

    public var rank: Rank {
        Rank(rawValue: (id / 4) + 2)!
    }

    public var suit: Suit {
        Suit(rawValue: id % 4)!
    }

    public init(rank: Rank, suit: Suit) {
        self.id = UInt8((Int(rank.rawValue) - 2) * 4 + Int(suit.rawValue))
    }

    public init?(id: UInt8) {
        guard id < 52 else { return nil }
        self.id = id
    }

    /// Parses strings like `"As"`, `"A♠"`, `"Td"`, `"10h"`.
    public init?(notation: String) {
        let trimmed = notation.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else { return nil }
        let suitChar = trimmed.last!
        let rankPart = String(trimmed.dropLast())

        let parsedRank: Rank?
        if rankPart == "10" {
            parsedRank = .ten
        } else if rankPart.count == 1, let first = rankPart.first {
            parsedRank = Rank.from(symbol: first)
        } else {
            parsedRank = nil
        }

        let parsedSuit: Suit?
        switch suitChar {
        case "c", "C", "♣": parsedSuit = .clubs
        case "d", "D", "♦": parsedSuit = .diamonds
        case "h", "H", "♥": parsedSuit = .hearts
        case "s", "S", "♠": parsedSuit = .spades
        default: parsedSuit = nil
        }

        guard let r = parsedRank, let s = parsedSuit else { return nil }
        self.init(rank: r, suit: s)
    }

    public static func < (lhs: Card, rhs: Card) -> Bool {
        if lhs.rank != rhs.rank {
            return lhs.rank < rhs.rank
        }
        return lhs.suit < rhs.suit
    }

    public var shortName: String {
        "\(rank.symbol)\(suit.symbol)"
    }

    public var asciiName: String {
        "\(rank.symbol)\(suit.letter)"
    }

    /// Ordered canonical 52-card deck.
    public static let allCards: [Card] = {
        var list: [Card] = []
        list.reserveCapacity(52)
        for id: UInt8 in 0..<52 {
            list.append(Card(id: id)!)
        }
        return list
    }()
}

/// Deterministic SplitMix64 PRNG for reproducible tests and Monte Carlo simulations.
public struct SeededRNG: RandomNumberGenerator, Sendable {
    private var state: UInt64

    public init(seed: UInt64) {
        self.state = seed == 0 ? 0x9E3779B97F4A7C15 : seed
    }

    public mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

/// Mutable 52-card deck supporting seeded and random shuffling plus dead-card removal.
public struct Deck: Sendable, Codable, Equatable {
    public private(set) var cards: [Card]

    public init(shuffledWithSeed seed: UInt64? = nil) {
        var copy = Card.allCards
        if let seed {
            var rng = SeededRNG(seed: seed)
            copy.shuffle(using: &rng)
        } else {
            copy.shuffle()
        }
        self.cards = copy
    }

    public mutating func shuffle(seed: UInt64? = nil) {
        if let seed {
            var rng = SeededRNG(seed: seed)
            cards.shuffle(using: &rng)
        } else {
            cards.shuffle()
        }
    }

    public mutating func remove(cards toRemove: [Card]) {
        let removeSet = Set(toRemove.map(\.id))
        cards.removeAll { removeSet.contains($0.id) }
    }

    public mutating func draw() -> Card? {
        guard !cards.isEmpty else { return nil }
        return cards.removeLast()
    }

    public mutating func draw(_ count: Int) -> [Card] {
        guard count > 0 else { return [] }
        let actual = min(count, cards.count)
        var out: [Card] = []
        out.reserveCapacity(actual)
        for _ in 0..<actual {
            if let card = draw() {
                out.append(card)
            }
        }
        return out
    }
}
