import Foundation

public struct EquityResult: Sendable, Equatable {
    public let winProbability: Double
    public let tieProbability: Double
    public let equity: Double
    public let iterations: Int

    public var equityPercent: Double {
        equity * 100.0
    }
}

/// Weighted pair of hole card IDs representing one specific 2-card combo in an opponent's range.
public struct WeightedCombo: Sendable, Equatable {
    public let card1ID: UInt8
    public let card2ID: UInt8
    public let weight: Double

    public init(card1ID: UInt8, card2ID: UInt8, weight: Double) {
        self.card1ID = card1ID
        self.card2ID = card2ID
        self.weight = weight
    }
}

/// Fast multiway Monte Carlo equity engine supporting 1..9 opponents and range-weighted sampling.
public enum EquityEngine {
    public static func estimateEquity(
        heroCards: [Card],
        board: [Card],
        opponentCount: Int,
        opponentWeightedRanges: [[WeightedCombo]]? = nil,
        iterations: Int = 1000,
        seed: UInt64? = nil
    ) -> EquityResult {
        guard heroCards.count == 2, opponentCount >= 1 else {
            return EquityResult(winProbability: 1, tieProbability: 0, equity: 1, iterations: 0)
        }

        let hero0 = heroCards[0].id
        let hero1 = heroCards[1].id
        let boardIDs = board.map(\.id)
        let neededBoard = max(0, 5 - boardIDs.count)

        var baseUsedMask: UInt64 = (UInt64(1) << hero0) | (UInt64(1) << hero1)
        for bid in boardIDs {
            baseUsedMask |= (UInt64(1) << bid)
        }

        var remainingDeck: [UInt8] = []
        remainingDeck.reserveCapacity(52 - 2 - boardIDs.count)
        for id: UInt8 in 0..<52 {
            if (baseUsedMask & (UInt64(1) << id)) == 0 {
                remainingDeck.append(id)
            }
        }

        // Pre-filter weighted ranges against dead cards & build cumulative weights for O(log N) sampling.
        var preparedRanges: [(combos: [WeightedCombo], prefixSums: [Double], totalWeight: Double)] = []
        if let ranges = opponentWeightedRanges {
            for r in ranges.prefix(opponentCount) {
                let valid = r.filter { combo in
                    let bit1 = UInt64(1) << combo.card1ID
                    let bit2 = UInt64(1) << combo.card2ID
                    return combo.weight > 0.001 && (baseUsedMask & (bit1 | bit2)) == 0
                }
                if !valid.isEmpty {
                    var sums: [Double] = []
                    sums.reserveCapacity(valid.count)
                    var running = 0.0
                    for c in valid {
                        running += c.weight
                        sums.append(running)
                    }
                    preparedRanges.append((valid, sums, running))
                } else {
                    preparedRanges.append(([], [], 0))
                }
            }
        }
        while preparedRanges.count < opponentCount {
            preparedRanges.append(([], [], 0))
        }

        var rng = SeededRNG(seed: seed ?? UInt64.random(in: 1...UInt64.max))
        var wins = 0.0
        var ties = 0.0
        let actualIterations = max(100, iterations)

        var oppCards = [(UInt8, UInt8)](repeating: (0, 0), count: opponentCount)
        var fullBoard: [UInt8] = boardIDs + [UInt8](repeating: 0, count: neededBoard)

        for _ in 0..<actualIterations {
            var usedMask = baseUsedMask

            // 1. Sample each opponent's 2 cards
            for oppIdx in 0..<opponentCount {
                var picked = false
                let rangeData = preparedRanges[oppIdx]
                if !rangeData.combos.isEmpty {
                    // Try up to 6 weighted draws to avoid card collision
                    for _ in 0..<6 {
                        let target = Double(rng.next() & 0xFFFF_FFFF) / Double(UInt32.max) * rangeData.totalWeight
                        let idx = lowerBound(rangeData.prefixSums, target: target)
                        let combo = rangeData.combos[min(idx, rangeData.combos.count - 1)]
                        let mask = (UInt64(1) << combo.card1ID) | (UInt64(1) << combo.card2ID)
                        if (usedMask & mask) == 0 {
                            usedMask |= mask
                            oppCards[oppIdx] = (combo.card1ID, combo.card2ID)
                            picked = true
                            break
                        }
                    }
                }

                if !picked {
                    // Fallback uniform draw from remaining deck
                    let c1 = drawUnused(from: remainingDeck, usedMask: &usedMask, rng: &rng)
                    let c2 = drawUnused(from: remainingDeck, usedMask: &usedMask, rng: &rng)
                    oppCards[oppIdx] = (c1, c2)
                }
            }

            // 2. Sample remaining community cards
            for bIdx in boardIDs.count..<5 {
                fullBoard[bIdx] = drawUnused(from: remainingDeck, usedMask: &usedMask, rng: &rng)
            }

            // 3. Evaluate Hero and all opponents
            let b0 = fullBoard[0], b1 = fullBoard[1], b2 = fullBoard[2], b3 = fullBoard[3], b4 = fullBoard[4]
            let heroScore = HandEvaluator.evaluate7CardIDs(hero0, hero1, b0, b1, b2, b3, b4)

            var bestOppScore: UInt32 = 0
            var tieCount = 0
            var heroLost = false

            for oppIdx in 0..<opponentCount {
                let (oc0, oc1) = oppCards[oppIdx]
                let oppScore = HandEvaluator.evaluate7CardIDs(oc0, oc1, b0, b1, b2, b3, b4)
                if oppScore > heroScore {
                    heroLost = true
                    break
                } else if oppScore == heroScore {
                    tieCount += 1
                }
                if oppScore > bestOppScore {
                    bestOppScore = oppScore
                }
            }

            if !heroLost {
                if tieCount == 0 {
                    wins += 1.0
                } else {
                    ties += 1.0 / Double(tieCount + 1)
                }
            }
        }

        let winProb = wins / Double(actualIterations)
        let tieProb = ties / Double(actualIterations)
        return EquityResult(
            winProbability: winProb,
            tieProbability: tieProb,
            equity: winProb + tieProb,
            iterations: actualIterations
        )
    }

    @inline(__always)
    private static func drawUnused(
        from deck: [UInt8],
        usedMask: inout UInt64,
        rng: inout SeededRNG
    ) -> UInt8 {
        let count = deck.count
        while true {
            let idx = Int(rng.next() % UInt64(count))
            let cardID = deck[idx]
            let bit = UInt64(1) << cardID
            if (usedMask & bit) == 0 {
                usedMask |= bit
                return cardID
            }
        }
    }

    @inline(__always)
    private static func lowerBound(_ prefixSums: [Double], target: Double) -> Int {
        var low = 0
        var high = prefixSums.count - 1
        while low < high {
            let mid = (low + high) >> 1
            if prefixSums[mid] < target {
                low = mid + 1
            } else {
                high = mid
            }
        }
        return low
    }
}
