import Foundation

/// Tracks estimated weighted 2-card hand ranges per seat during a hand, updating dynamically as players act.
public struct OpponentRangeModel: Sendable {
    /// Seat -> [HandCode: Weight (0.0...1.0)]
    public private(set) var seatWeights: [Int: [String: Double]] = [:]

    private static let allCanonicalHands: [CanonicalHand] = {
        var list: [CanonicalHand] = []
        let ranks = Rank.allCases
        for i in 0..<ranks.count {
            for j in i..<ranks.count {
                let low = ranks[i]
                let high = ranks[j]
                if low == high {
                    list.append(CanonicalHand(highRank: high, lowRank: low, suited: false))
                } else {
                    list.append(CanonicalHand(highRank: high, lowRank: low, suited: true))
                    list.append(CanonicalHand(highRank: high, lowRank: low, suited: false))
                }
            }
        }
        return list
    }()

    public init() {}

    public mutating func resetForNewHand(players: [Player]) {
        seatWeights = [:]
        for p in players where !p.isSittingOut {
            var map: [String: Double] = [:]
            map.reserveCapacity(169)
            for hand in Self.allCanonicalHands {
                map[hand.code] = 1.0
            }
            seatWeights[p.seatIndex] = map
        }
    }

    public mutating func updateAfterAction(
        seatIndex: Int,
        action: PlayerAction,
        street: Street,
        position: Position,
        archetype: BotArchetype?,
        preflopRaiseCountBefore: Int,
        board: [Card]
    ) {
        guard var weights = seatWeights[seatIndex] else { return }
        let looseness = archetype?.profile.openLooseness ?? 1.0
        let threeBetBias = archetype?.profile.threeBetBias ?? 1.0

        if street == .preflop {
            switch action {
            case .fold:
                seatWeights[seatIndex] = [:]
                return
            case .raise, .bet, .allIn:
                if preflopRaiseCountBefore == 0 {
                    // Open-raise narrowing
                    let threshold = max(35.0, PreflopRanges.rfiScoreThreshold(position: position, tableSize: .nine) - (looseness - 1.0) * 14.0)
                    for hand in Self.allCanonicalHands {
                        let s = hand.powerScore
                        let w: Double
                        if s >= threshold + 4 { w = 1.0 }
                        else if s >= threshold - 4 { w = 0.55 }
                        else if looseness > 1.25 && s >= threshold - 12 { w = 0.25 }
                        else { w = 0.04 }
                        weights[hand.code] = (weights[hand.code] ?? 1.0) * w
                    }
                } else {
                    // 3-bet / 4-bet narrowing
                    let minScore = max(62.0, 82.0 - (threeBetBias - 1.0) * 12.0)
                    for hand in Self.allCanonicalHands {
                        let s = hand.powerScore
                        let isBluffSuitedAce = (hand.highRank == .ace && hand.suited && hand.lowRank <= .five)
                        let w: Double
                        if s >= minScore { w = 1.0 }
                        else if isBluffSuitedAce && threeBetBias >= 0.9 { w = 0.45 }
                        else { w = 0.03 }
                        weights[hand.code] = (weights[hand.code] ?? 1.0) * w
                    }
                }
            case .call:
                if preflopRaiseCountBefore == 0 {
                    // Limping range: capped, rarely AA/KK unless Tricky
                    let slowplay = archetype?.profile.slowplayProbability ?? 0.08
                    for hand in Self.allCanonicalHands {
                        let s = hand.powerScore
                        let w: Double
                        if s >= 88 { w = slowplay }
                        else if s >= 48 && s <= 78 { w = 0.9 }
                        else if hand.isPair || hand.suited { w = 0.75 }
                        else { w = 0.15 * looseness }
                        weights[hand.code] = (weights[hand.code] ?? 1.0) * w
                    }
                } else {
                    // Cold-calling an open or 3-bet: medium-strong pairs, suited broadways, connectors; rarely AA/KK
                    let callFloor = max(40.0, 58.0 - (looseness - 1.0) * 15.0)
                    for hand in Self.allCanonicalHands {
                        let s = hand.powerScore
                        let w: Double
                        if s >= 94 { w = (archetype == .tricky ? 0.35 : 0.12) }
                        else if s >= callFloor { w = 0.95 }
                        else if hand.isPair { w = 0.70 }
                        else if hand.suited && s >= callFloor - 8 { w = 0.50 }
                        else { w = 0.06 }
                        weights[hand.code] = (weights[hand.code] ?? 1.0) * w
                    }
                }
            case .check:
                break
            }
        } else if board.count >= 3 {
            // Postflop range narrowing based on board interaction
            let boardRanks = Set(board.map(\.rank))
            let topBoard = board.map(\.rank).max() ?? .two
            let boardSuits = Dictionary(grouping: board, by: \.suit)
            let flushSuit = boardSuits.first(where: { $0.value.count >= 2 })?.key

            switch action {
            case .fold:
                seatWeights[seatIndex] = [:]
                return
            case .bet, .raise, .allIn:
                let bluffBias = archetype?.profile.bluffFrequency ?? 0.25
                for hand in Self.allCanonicalHands {
                    let connects = boardRanks.contains(hand.highRank) || boardRanks.contains(hand.lowRank)
                    let overpair = hand.isPair && hand.highRank > topBoard
                    let drawsOrBroadways = hand.suited && (flushSuit != nil || hand.highRank >= .ten)
                    let mult: Double
                    if overpair || connects { mult = 1.0 }
                    else if drawsOrBroadways { mult = 0.45 + bluffBias * 0.5 }
                    else { mult = 0.12 + bluffBias * 0.35 }
                    weights[hand.code] = (weights[hand.code] ?? 1.0) * mult
                }
            case .call:
                let callLoose = archetype?.profile.callDownLooseness ?? 1.0
                for hand in Self.allCanonicalHands {
                    let connects = boardRanks.contains(hand.highRank) || boardRanks.contains(hand.lowRank)
                    let pocket = hand.isPair
                    let mult: Double
                    if connects || pocket { mult = 1.0 }
                    else if hand.suited { mult = 0.45 * min(1.4, callLoose) }
                    else { mult = 0.12 * min(1.5, callLoose) }
                    weights[hand.code] = (weights[hand.code] ?? 1.0) * mult
                }
            case .check:
                for hand in Self.allCanonicalHands {
                    let strong = (hand.isPair && hand.highRank > topBoard) || (boardRanks.contains(hand.highRank) && hand.lowRank >= .queen)
                    let mult = strong ? (archetype == .tricky ? 0.85 : 0.45) : 0.95
                    weights[hand.code] = (weights[hand.code] ?? 1.0) * mult
                }
            }
        }

        seatWeights[seatIndex] = weights
    }

    /// Expands a seat's canonical hand weights into concrete `WeightedCombo`s excluding known dead cards.
    public func weightedCombos(for seatIndex: Int, deadCards: Set<UInt8>) -> [WeightedCombo] {
        guard let weights = seatWeights[seatIndex], !weights.isEmpty else { return [] }
        var combos: [WeightedCombo] = []
        combos.reserveCapacity(400)

        for i: UInt8 in 0..<51 {
            if deadCards.contains(i) { continue }
            let c1 = Card(id: i)!
            for j: UInt8 in (i + 1)..<52 {
                if deadCards.contains(j) { continue }
                let c2 = Card(id: j)!
                let code = CanonicalHand(cards: [c1, c2]).code
                let w = weights[code] ?? 0.05
                if w > 0.04 {
                    combos.append(WeightedCombo(card1ID: i, card2ID: j, weight: w))
                }
            }
        }
        return combos
    }

    /// Produces a crisp Vietnamese summary of what an opponent's estimated range looks like.
    public func describeRangeVietnamese(for player: Player, state: GameState) -> String {
        let arch = player.archetype ?? .tag
        if state.street == .preflop {
            if state.preflopRaiseCount >= 2 && state.preflopAggressorSeat == player.seatIndex {
                switch arch {
                case .nit: return "3-Bet của Nit: Rất hẹp (QQ+, AK, thỉnh thoảng JJ)."
                case .callingStation: return "Calling Station 3-Bet: Cực hiếm — gần như chắc chắn AA/KK/QQ/AK."
                case .lag: return "3-Bet của LAG: Rộng & áp lực (TT+, AQs+, AK, thêm A5s-A2s, KQs, suited connectors)."
                default: return "3-Bet \(player.position.shortName): Value (JJ+, AQs+, AK) + một ít A5s-A4s bluff."
                }
            } else if state.preflopAggressorSeat == player.seatIndex {
                return "Open từ \(player.position.shortName) (\(arch.shortTag)): Tập trung cặp đôi, Broadway, Át đồng chất."
            } else {
                return "Call/Limp (\(arch.shortTag)): Range bị giới hạn (cặp nhỏ-trung 22-JJ, suited connectors, Axs)."
            }
        } else {
            let vpip = Int(player.hud.vpip.rounded())
            let af = String(format: "%.1f", player.hud.aggressionFactor)
            return "\(player.name) (\(arch.shortTag), VPIP \(vpip)%, AF \(af)): \(arch.strategySummary)"
        }
    }
}
