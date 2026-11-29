import Foundation

public enum RangeActionKind: String, Codable, Sendable {
    case raise = "Raise / 3-Bet"
    case call = "Call / Theo"
    case mixed = "Trộn (Raise/Call)"
    case fold = "Fold / Bỏ"
}

public struct RangeChartCell: Identifiable, Sendable, Equatable {
    public var id: String { code }
    public let row: Int
    public let col: Int
    public let code: String
    public let action: RangeActionKind
    public let frequency: Double
}

/// Canonical 169-hand representation (e.g., "AA", "AKs", "AKo") and Full-Ring 8/9/10-max GTO baseline charts.
public struct CanonicalHand: Sendable, Hashable {
    public let highRank: Rank
    public let lowRank: Rank
    public let suited: Bool

    public var isPair: Bool { highRank == lowRank }

    public var code: String {
        if isPair {
            return "\(highRank.symbol)\(lowRank.symbol)"
        }
        return "\(highRank.symbol)\(lowRank.symbol)\(suited ? "s" : "o")"
    }

    public init(cards: [Card]) {
        precondition(cards.count == 2)
        let c0 = cards[0]
        let c1 = cards[1]
        if c0.rank >= c1.rank {
            self.highRank = c0.rank
            self.lowRank = c1.rank
        } else {
            self.highRank = c1.rank
            self.lowRank = c0.rank
        }
        self.suited = (c0.rank != c1.rank) && (c0.suit == c1.suit)
    }

    public init(highRank: Rank, lowRank: Rank, suited: Bool) {
        if highRank >= lowRank {
            self.highRank = highRank
            self.lowRank = lowRank
        } else {
            self.highRank = lowRank
            self.lowRank = highRank
        }
        self.suited = (highRank != lowRank) && suited
    }

    /// Continuous 0..100 full-ring cash hand power score (tuned for 100 BB NLHE).
    public var powerScore: Double {
        let hi = Double(highRank.rawValue) // 2..14
        let lo = Double(lowRank.rawValue)
        let gap = hi - lo

        if isPair {
            // AA=100, KK=96, QQ=92, JJ=88, TT=84, 99=79, 88=74, 77=69, 66=64, 55=60, 44=56, 33=53, 22=50
            let base: [Int: Double] = [
                14: 100, 13: 96, 12: 92, 11: 88, 10: 84,
                9: 79, 8: 74, 7: 69, 6: 64, 5: 60, 4: 56, 3: 53, 2: 50
            ]
            return base[Int(highRank.rawValue)] ?? 50
        }

        var score = (hi * 3.1) + (lo * 1.45)
        if suited { score += 9.5 }

        // Connectedness bonus (suited connectors & broadways play great deep-stacked)
        if gap == 1 { score += suited ? 7.0 : 3.5 }
        else if gap == 2 { score += suited ? 4.5 : 1.5 }
        else if gap == 3 { score += suited ? 2.0 : 0.0 }
        else if gap >= 5 { score -= (gap - 4) * 1.6 }

        // Broadway bonus
        if hi >= 12 && lo >= 10 { score += 6.5 }
        // Suited Ace wheel/nut flush bonus
        if highRank == .ace && suited { score += 5.5 }
        if highRank == .king && suited { score += 2.5 }

        // Explicit adjustments for classic benchmark hands
        switch code {
        case "AKs": return 94
        case "AKo": return 90
        case "AQs": return 87
        case "AJs": return 82
        case "KQs": return 82
        case "AQo": return 80
        case "ATs": return 77
        case "KJs": return 77
        case "QJs": return 75
        case "JTs": return 74
        case "AJo": return 73
        case "KQo": return 74
        case "KTs": return 72
        case "QTs": return 71
        case "T9s": return 69
        case "A5s": return 70
        case "A4s": return 68
        case "98s": return 66
        case "87s": return 64
        case "76s": return 61
        case "ATo": return 66
        case "KJo": return 67
        case "QJo": return 64
        default:
            return min(95, max(5, score))
        }
    }

    public var vietnameseCategoryLabel: String {
        if isPair && highRank >= .queen { return "Cặp bài lớn (Premium Pair)" }
        if isPair && highRank >= .nine { return "Cặp bài khá (Medium-High Pair)" }
        if isPair { return "Đôi nhỏ (Set-mine / Small Pair)" }
        if code == "AKs" || code == "AKo" || code == "AQs" { return "Bài Premium Broadway" }
        if highRank >= .ten && lowRank >= .ten { return "Broadway (Hai lá cao)" }
        if highRank == .ace && suited { return "Át đồng chất (Suited Ace)" }
        if suited && (highRank.rawValue - lowRank.rawValue) <= 2 && lowRank >= .five {
            return "Bài nối đồng chất (Suited Connector)"
        }
        if highRank == .ace { return "Át lẻ (Offsuit Ace)" }
        if suited { return "Bài đồng chất (Suited)" }
        return "Bài yếu / Không kết nối"
    }
}

public enum PreflopAdviceAction: Sendable, Equatable {
    case openRaise(bb: Double)
    case isoRaise(bb: Double)
    case threeBet(toMultipleOfOpen: Double)
    case fourBet(toMultipleOfThreeBet: Double)
    case call
    case limp
    case fold
    case allInJam
}

/// Full-Ring (8/9/10-max) preflop strategy reference & range matrix generator.
public enum PreflopRanges {
    public static let gridRanks: [Rank] = Rank.allCases.sorted(by: >)

    /// Minimum `powerScore` threshold to Open-Raise (RFI) cleanly in Full-Ring cash (100 BB).
    public static func rfiScoreThreshold(position: Position, tableSize: TableSize) -> Double {
        let ringAdjustment: Double
        switch tableSize {
        case .ten: ringAdjustment = 1.5
        case .nine: ringAdjustment = 0.0
        case .eight: ringAdjustment = -1.5
        }

        let base: Double
        switch position {
        case .utg: base = 71.0     // ~11% (77+, ATs+, KJs+, QJs, JTs, AQo+, KQo)
        case .utg1: base = 68.5    // ~13-14%
        case .utg2: base = 66.0    // ~16%
        case .mp: base = 63.5      // ~18%
        case .lj: base = 61.5      // ~20%
        case .hj: base = 58.0      // ~25%
        case .co: base = 53.0      // ~31%
        case .btn: base = 44.0     // ~44%
        case .sb: base = 48.0      // ~38%
        case .bb: base = 40.0
        }
        return base + ringAdjustment
    }

    /// Evaluates Hero/GTO preflop decision for an unraised pot (RFI or vs Limpers).
    public static func evaluateUnopenedOrLimped(
        hand: CanonicalHand,
        position: Position,
        tableSize: TableSize,
        limperCount: Int,
        effectiveStackBB: Double
    ) -> (primary: PreflopAdviceAction, mixSummary: String) {
        let score = hand.powerScore
        let threshold = rfiScoreThreshold(position: position, tableSize: tableSize)

        if effectiveStackBB <= 14.0 {
            if score >= threshold - 4.0 {
                return (.allInJam, "All-in (Short Stack) 85% · Fold 15%")
            }
            return (.fold, "Fold 100%")
        }

        if limperCount == 0 {
            let openBB: Double = (position == .sb) ? 3.0 : (position == .btn ? 2.5 : 3.0)
            if score >= threshold + 3.0 {
                return (.openRaise(bb: openBB), "Raise \(openBB) BB 100%")
            } else if score >= threshold - 1.5 {
                return (.openRaise(bb: openBB), "Raise \(openBB) BB 70% · Fold 30%")
            } else {
                return (.fold, "Fold 100%")
            }
        } else {
            // Facing limpers (common in $5/$10 home games): Isolate strong hands, over-limp speculative pairs/suited
            let isoThreshold = threshold + Double(min(limperCount, 3)) * 2.2
            let isoSize = 3.0 + Double(limperCount)
            if score >= isoThreshold {
                return (.isoRaise(bb: isoSize), "Iso-Raise \(Int(isoSize)) BB 90% · Call 10%")
            }
            // Speculative multiway hands love cheap limped pots in late position or SB/BB
            let isSpeculative = hand.isPair || (hand.suited && (hand.highRank == .ace || (hand.highRank.rawValue - hand.lowRank.rawValue) <= 2 && hand.lowRank >= .five))
            if isSpeculative && (position.group == .late || position == .sb || position == .mp || position == .hj || position == .lj) {
                return (.limp, "Over-limp (Call $10) 75% · Iso-Raise 25%")
            }
            if position == .sb && score >= 46.0 {
                return (.limp, "Complete SB ($5) 85% · Fold 15%")
            }
            return (.fold, "Fold 100%")
        }
    }

    /// Evaluates preflop decision when facing a single open-raise (and optional callers).
    public static func evaluateVsOpen(
        hand: CanonicalHand,
        heroPosition: Position,
        openerPosition: Position,
        numCallers: Int,
        openSizeBB: Double,
        effectiveStackBB: Double
    ) -> (primary: PreflopAdviceAction, mixSummary: String) {
        let score = hand.powerScore
        // Opener tightening factor: UTG open is much stronger than BTN open
        let openerTightness: Double
        switch openerPosition {
        case .utg, .utg1: openerTightness = 6.5
        case .utg2, .mp, .lj: openerTightness = 3.5
        case .hj: openerTightness = 1.5
        case .co: openerTightness = -1.5
        case .btn, .sb: openerTightness = -4.0
        case .bb: openerTightness = 0.0
        }

        // Value 3-bet threshold
        let value3BetThreshold = 82.0 + max(0, openerTightness * 0.7)
        // Polarized bluff 3-bet candidates (suited Aces A5s-A2s, KQo/AJo vs late)
        let isBluff3BetCandidate = (hand.highRank == .ace && hand.suited && hand.lowRank <= .five && hand.lowRank >= .two)
            || (hand.code == "KJs" || hand.code == "KTs" || hand.code == "QJs")

        // BB gets great pot odds (especially multiway)
        let isBB = (heroPosition == .bb)
        let callBase: Double
        if isBB {
            callBase = 52.0 + openerTightness * 0.5 - Double(min(numCallers, 3)) * 2.5 + max(0, (openSizeBB - 3.0) * 3.0)
        } else {
            let ipBonus = Position.isInPosition(hero: heroPosition, vs: openerPosition) ? -3.0 : 3.5
            let multiwaySpecBonus = (hand.isPair || (hand.suited && hand.highRank.rawValue - hand.lowRank.rawValue <= 2)) && numCallers >= 1 ? -5.0 : 0.0
            callBase = 64.0 + openerTightness * 0.7 + ipBonus + multiwaySpecBonus + max(0, (openSizeBB - 3.0) * 3.5)
        }

        if effectiveStackBB <= 20.0 && score >= value3BetThreshold - 3.0 {
            return (.allInJam, "3-Bet All-in 90% · Call 10%")
        }

        let threeBetMultiplier = Position.isInPosition(hero: heroPosition, vs: openerPosition) ? 3.0 : 3.8
        if score >= value3BetThreshold {
            return (.threeBet(toMultipleOfOpen: threeBetMultiplier), "3-Bet (Value) 85% · Call 15%")
        }

        if isBluff3BetCandidate && numCallers == 0 && (heroPosition == .btn || heroPosition == .co || heroPosition == .sb || heroPosition == .bb) && openerPosition.group != .early {
            return (.threeBet(toMultipleOfOpen: threeBetMultiplier), "3-Bet (Bluff/Blockers) 55% · Call 45%")
        }

        if score >= callBase {
            return (.call, "Call 85% · 3-Bet 15%")
        }

        // Set mining with small pocket pairs when deep (> 12x call amount)
        if hand.isPair && effectiveStackBB >= openSizeBB * 12.0 && openSizeBB <= 4.0 {
            return (.call, "Call (Săn Set - Implied Odds) 80% · Fold 20%")
        }

        return (.fold, "Fold 100%")
    }

    /// Evaluates facing a 3-bet or 4-bet preflop.
    public static func evaluateVsThreeBet(
        hand: CanonicalHand,
        heroPosition: Position,
        aggressorPosition: Position,
        raiseCount: Int,
        callBB: Double,
        effectiveStackBB: Double
    ) -> (primary: PreflopAdviceAction, mixSummary: String) {
        let score = hand.powerScore
        if raiseCount >= 3 {
            // Facing 4-bet+
            if score >= 94.0 { // AA, KK, AKs
                return (.allInJam, "5-Bet All-in 90% · Call 10%")
            }
            if score >= 88.0 && effectiveStackBB >= 45.0 { // QQ, AKo, JJ
                return (.call, "Call 70% · All-in 30%")
            }
            return (.fold, "Fold 95% · Call 5%")
        }

        // Facing 3-bet
        let inPosition = Position.isInPosition(hero: heroPosition, vs: aggressorPosition)
        if score >= 92.0 { // AA, KK, AKs, QQ
            if effectiveStackBB <= 45.0 {
                return (.allInJam, "4-Bet All-in 95%")
            }
            return (.fourBet(toMultipleOfThreeBet: inPosition ? 2.3 : 2.6), "4-Bet (Value) 85% · Call 15%")
        }
        if score >= 76.0 || (inPosition && score >= 71.0) {
            if callBB <= effectiveStackBB * 0.22 {
                return (.call, "Call giữ pot 80% · Fold 20%")
            }
        }
        if hand.code == "A5s" && inPosition {
            return (.fourBet(toMultipleOfThreeBet: 2.3), "4-Bet Bluff (A5s blocker) 40% · Fold 60%")
        }
        return (.fold, "Fold (Tôn trọng 3-Bet bàn Full-Ring) 95%")
    }

    /// Generates the 13x13 grid data for the SwiftUI `RangeChartView`.
    public static func buildChartMatrix(position: Position, tableSize: TableSize) -> [RangeChartCell] {
        var cells: [RangeChartCell] = []
        cells.reserveCapacity(169)

        let threshold = rfiScoreThreshold(position: position, tableSize: tableSize)

        for row in 0..<13 {
            for col in 0..<13 {
                let r1 = gridRanks[row]
                let r2 = gridRanks[col]
                let hand: CanonicalHand
                if row == col {
                    hand = CanonicalHand(highRank: r1, lowRank: r2, suited: false)
                } else if col > row {
                    // Upper right = suited
                    hand = CanonicalHand(highRank: r1, lowRank: r2, suited: true)
                } else {
                    // Lower left = offsuit
                    hand = CanonicalHand(highRank: r2, lowRank: r1, suited: false)
                }

                let score = hand.powerScore
                let action: RangeActionKind
                let freq: Double
                if score >= threshold + 3.0 {
                    action = .raise
                    freq = 1.0
                } else if score >= threshold - 2.0 {
                    action = .mixed
                    freq = 0.65
                } else if (position == .sb || position == .bb) && score >= threshold - 7.0 {
                    action = .call
                    freq = 0.50
                } else {
                    action = .fold
                    freq = 0.0
                }

                cells.append(
                    RangeChartCell(
                        row: row,
                        col: col,
                        code: hand.code,
                        action: action,
                        frequency: freq
                    )
                )
            }
        }
        return cells
    }
}
