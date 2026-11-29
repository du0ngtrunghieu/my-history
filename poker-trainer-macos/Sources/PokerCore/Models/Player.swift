import Foundation

/// Distinct intelligent bot archetypes representing a realistic Vietnamese 8-10 player cash table.
public enum BotArchetype: String, CaseIterable, Codable, Sendable, Identifiable {
    case gtoShark = "GTO Shark"
    case tag = "TAG"
    case lag = "LAG"
    case callingStation = "Calling Station"
    case nit = "Nit"
    case tricky = "Tricky"

    public var id: String { rawValue }

    public var shortTag: String {
        switch self {
        case .gtoShark: "SHARK"
        case .tag: "TAG"
        case .lag: "LAG"
        case .callingStation: "CS"
        case .nit: "NIT"
        case .tricky: "TRAP"
        }
    }

    public var vietnameseName: String {
        switch self {
        case .gtoShark: "GTO Shark (Cân bằng)"
        case .tag: "TAG (Chặt & Chủ động)"
        case .lag: "LAG (Rộng & Áp lực)"
        case .callingStation: "Calling Station (Ưa theo)"
        case .nit: "Nit (Siêu chặt)"
        case .tricky: "Tricky (Gài bẫy)"
        }
    }

    public var strategySummary: String {
        switch self {
        case .gtoShark:
            "Đánh theo vị trí, sizing chuẩn, cân bằng value & bluff bằng blocker, thích nghi HUD đối thủ."
        case .tag:
            "Chọn bài kỹ ở đầu bàn, C-bet chọn lọc, ít bluff liều ở river."
        case .lag:
            "Mở rộng range, 3-bet và barrel gây áp lực liên tục khi có vị trí hoặc bài chờ."
        case .callingStation:
            "Rất thích call với đôi nhỏ và bài chờ, hiếm khi raise bluff. Đừng bluff họ — hãy value bet mạnh!"
        case .nit:
            "Chỉ vào pot với bài rất mạnh. Khi Nit raise lớn ở Turn/River, thường là bài cực to."
        case .tricky:
            "Hay check-raise, slowplay set/hai đôi và thỉnh thoảng limp-reraise preflop."
        }
    }

    public struct BehavioralProfile: Sendable {
        public let openLooseness: Double      // 0.65 (Nit) -> 1.45 (LAG)
        public let threeBetBias: Double       // 0.45 -> 1.55
        public let cbetFrequency: Double      // 0.35 -> 0.80
        public let bluffFrequency: Double     // 0.12 -> 0.55
        public let callDownLooseness: Double  // 0.70 (Nit) -> 1.60 (Calling Station)
        public let slowplayProbability: Double
        public let limpTendency: Double
        public let heroAdaptationWeight: Double
    }

    public var profile: BehavioralProfile {
        switch self {
        case .gtoShark:
            BehavioralProfile(
                openLooseness: 1.00,
                threeBetBias: 1.05,
                cbetFrequency: 0.66,
                bluffFrequency: 0.34,
                callDownLooseness: 1.00,
                slowplayProbability: 0.12,
                limpTendency: 0.02,
                heroAdaptationWeight: 0.85
            )
        case .tag:
            BehavioralProfile(
                openLooseness: 0.90,
                threeBetBias: 0.95,
                cbetFrequency: 0.62,
                bluffFrequency: 0.24,
                callDownLooseness: 0.92,
                slowplayProbability: 0.08,
                limpTendency: 0.04,
                heroAdaptationWeight: 0.50
            )
        case .lag:
            BehavioralProfile(
                openLooseness: 1.38,
                threeBetBias: 1.45,
                cbetFrequency: 0.76,
                bluffFrequency: 0.48,
                callDownLooseness: 1.12,
                slowplayProbability: 0.10,
                limpTendency: 0.05,
                heroAdaptationWeight: 0.65
            )
        case .callingStation:
            BehavioralProfile(
                openLooseness: 1.28,
                threeBetBias: 0.40,
                cbetFrequency: 0.36,
                bluffFrequency: 0.10,
                callDownLooseness: 1.65,
                slowplayProbability: 0.18,
                limpTendency: 0.46,
                heroAdaptationWeight: 0.10
            )
        case .nit:
            BehavioralProfile(
                openLooseness: 0.62,
                threeBetBias: 0.60,
                cbetFrequency: 0.52,
                bluffFrequency: 0.12,
                callDownLooseness: 0.68,
                slowplayProbability: 0.05,
                limpTendency: 0.08,
                heroAdaptationWeight: 0.25
            )
        case .tricky:
            BehavioralProfile(
                openLooseness: 1.05,
                threeBetBias: 1.10,
                cbetFrequency: 0.48,
                bluffFrequency: 0.36,
                callDownLooseness: 1.08,
                slowplayProbability: 0.38,
                limpTendency: 0.22,
                heroAdaptationWeight: 0.60
            )
        }
    }
}

/// Per-player observed HUD statistics updated live across hands.
public struct HUDStats: Codable, Sendable, Equatable {
    public var handsPlayed: Int = 0
    public var vpipHands: Int = 0
    public var pfrHands: Int = 0
    public var threeBetOpps: Int = 0
    public var threeBetCount: Int = 0
    public var cbetOpps: Int = 0
    public var cbetCount: Int = 0
    public var foldToCbetOpps: Int = 0
    public var foldToCbetCount: Int = 0
    public var betsAndRaises: Int = 0
    public var calls: Int = 0
    public var sawFlop: Int = 0
    public var wentToShowdown: Int = 0
    public var wonAtShowdown: Int = 0

    public init() {}

    public var vpip: Double {
        guard handsPlayed > 0 else { return 0 }
        return Double(vpipHands) / Double(handsPlayed) * 100.0
    }

    public var pfr: Double {
        guard handsPlayed > 0 else { return 0 }
        return Double(pfrHands) / Double(handsPlayed) * 100.0
    }

    public var threeBetPct: Double {
        guard threeBetOpps > 0 else { return 0 }
        return Double(threeBetCount) / Double(threeBetOpps) * 100.0
    }

    public var cbetPct: Double {
        guard cbetOpps > 0 else { return 0 }
        return Double(cbetCount) / Double(cbetOpps) * 100.0
    }

    public var foldToCbetPct: Double {
        guard foldToCbetOpps > 0 else { return 0 }
        return Double(foldToCbetCount) / Double(foldToCbetOpps) * 100.0
    }

    public var aggressionFactor: Double {
        if calls == 0 {
            return betsAndRaises > 0 ? Double(betsAndRaises) : 1.0
        }
        return Double(betsAndRaises) / Double(calls)
    }

    public var wtsdPct: Double {
        guard sawFlop > 0 else { return 0 }
        return Double(wentToShowdown) / Double(sawFlop) * 100.0
    }

    public var compactLabel: String {
        guard handsPlayed > 0 else { return "0/0" }
        return "\(Int(vpip.rounded()))/\(Int(pfr.rounded()))"
    }
}

public struct ActionDisplay: Codable, Sendable, Equatable {
    public enum Kind: String, Codable, Sendable {
        case fold
        case check
        case call
        case bet
        case raise
        case allIn
        case smallBlind
        case bigBlind
    }

    public let kind: Kind
    public let text: String
    public let amount: Int

    public init(kind: Kind, text: String, amount: Int = 0) {
        self.kind = kind
        self.text = text
        self.amount = amount
    }
}

public struct Player: Identifiable, Codable, Sendable, Equatable {
    public var id: Int { seatIndex }
    public let seatIndex: Int
    public var name: String
    public let isHero: Bool
    public var archetype: BotArchetype?
    public var chips: Int
    public var totalBuyInChips: Int
    public var buyInCount: Int
    public var holeCards: [Card]
    public var currentStreetBet: Int
    public var totalHandContribution: Int
    public var isFolded: Bool
    public var isAllIn: Bool
    public var isSittingOut: Bool
    public var position: Position
    public var lastAction: ActionDisplay?
    public var hud: HUDStats
    public var revealedAtShowdown: Bool

    public init(
        seatIndex: Int,
        name: String,
        isHero: Bool,
        archetype: BotArchetype? = nil,
        chips: Int = PokerCurrency.buyInChips,
        totalBuyInChips: Int = PokerCurrency.buyInChips,
        buyInCount: Int = 1,
        position: Position = .utg
    ) {
        self.seatIndex = seatIndex
        self.name = name
        self.isHero = isHero
        self.archetype = archetype
        self.chips = chips
        self.totalBuyInChips = totalBuyInChips
        self.buyInCount = buyInCount
        self.holeCards = []
        self.currentStreetBet = 0
        self.totalHandContribution = 0
        self.isFolded = false
        self.isAllIn = false
        self.isSittingOut = false
        self.position = position
        self.lastAction = nil
        self.hud = HUDStats()
        self.revealedAtShowdown = false
    }

    public var netProfitChips: Int {
        chips - totalBuyInChips
    }

    public var netProfitVND: Int {
        PokerCurrency.chipsToVND(netProfitChips)
    }

    public var isActiveInHand: Bool {
        !isSittingOut && !isFolded
    }

    public var canActInBettingRound: Bool {
        !isSittingOut && !isFolded && !isAllIn && chips > 0
    }

    /// Creates a balanced, realistic Vietnamese cash-game roster for 8, 9, or 10 players.
    public static func defaultRoster(tableSize: TableSize, startingChips: Int = PokerCurrency.buyInChips) -> [Player] {
        let botTemplates: [(String, BotArchetype)] = [
            ("Tuấn Shark", .gtoShark),
            ("Lan TAG", .tag),
            ("Hùng LAG", .lag),
            ("Nam Station", .callingStation),
            ("Khoa Nit", .nit),
            ("Vy Trap", .tricky),
            ("Đức Pro", .gtoShark),
            ("Bảo Loose", .callingStation),
            ("Minh Solid", .tag)
        ]

        var players: [Player] = [
            Player(
                seatIndex: 0,
                name: "Bạn (Hero)",
                isHero: true,
                archetype: nil,
                chips: startingChips,
                totalBuyInChips: startingChips,
                buyInCount: 1
            )
        ]

        let botCount = tableSize.rawValue - 1
        for i in 0..<botCount {
            let template = botTemplates[i]
            players.append(
                Player(
                    seatIndex: i + 1,
                    name: template.0,
                    isHero: false,
                    archetype: template.1,
                    chips: startingChips,
                    totalBuyInChips: startingChips,
                    buyInCount: 1
                )
            )
        }
        return players
    }
}
