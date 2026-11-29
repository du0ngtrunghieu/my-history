import Foundation

public enum HandCategory: UInt8, Codable, Sendable, Comparable, CaseIterable {
    case highCard = 0
    case onePair = 1
    case twoPair = 2
    case threeOfAKind = 3
    case straight = 4
    case flush = 5
    case fullHouse = 6
    case fourOfAKind = 7
    case straightFlush = 8
    case royalFlush = 9

    public static func < (lhs: HandCategory, rhs: HandCategory) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    public var vietnameseName: String {
        switch self {
        case .highCard: "Mậu thầu (High Card)"
        case .onePair: "Một đôi (One Pair)"
        case .twoPair: "Hai đôi (Two Pair)"
        case .threeOfAKind: "Sám cô (Three of a Kind)"
        case .straight: "Sảnh (Straight)"
        case .flush: "Thùng (Flush)"
        case .fullHouse: "Cù lũ (Full House)"
        case .fourOfAKind: "Tứ quý (Four of a Kind)"
        case .straightFlush: "Thùng phá sảnh (Straight Flush)"
        case .royalFlush: "Sảnh chúa (Royal Flush)"
        }
    }

    public var englishName: String {
        switch self {
        case .highCard: "High Card"
        case .onePair: "One Pair"
        case .twoPair: "Two Pair"
        case .threeOfAKind: "Three of a Kind"
        case .straight: "Straight"
        case .flush: "Flush"
        case .fullHouse: "Full House"
        case .fourOfAKind: "Four of a Kind"
        case .straightFlush: "Straight Flush"
        case .royalFlush: "Royal Flush"
        }
    }
}

public struct EvaluatedHand: Sendable, Equatable, Comparable {
    public let score: UInt32
    public let category: HandCategory
    public let primaryRanks: [Rank]

    public static func < (lhs: EvaluatedHand, rhs: EvaluatedHand) -> Bool {
        lhs.score < rhs.score
    }

    public var vietnameseDescription: String {
        switch category {
        case .royalFlush:
            return "Sảnh chúa (Royal Flush)"
        case .straightFlush:
            let hi = primaryRanks.first?.displayFace ?? ""
            return "Thùng phá sảnh tới \(hi)"
        case .fourOfAKind:
            let q = primaryRanks.first?.displayFace ?? ""
            return "Tứ quý \(q)"
        case .fullHouse:
            let t = primaryRanks.first?.displayFace ?? ""
            let p = primaryRanks.dropFirst().first?.displayFace ?? ""
            return "Cù lũ \(t) đầy \(p)"
        case .flush:
            let hi = primaryRanks.first?.displayFace ?? ""
            return "Thùng \(hi) cao"
        case .straight:
            let hi = primaryRanks.first?.displayFace ?? ""
            return "Sảnh tới \(hi)"
        case .threeOfAKind:
            let t = primaryRanks.first?.displayFace ?? ""
            return "Sám \(t)"
        case .twoPair:
            let p1 = primaryRanks.first?.displayFace ?? ""
            let p2 = primaryRanks.dropFirst().first?.displayFace ?? ""
            return "Hai đôi \(p1) & \(p2)"
        case .onePair:
            let p = primaryRanks.first?.displayFace ?? ""
            return "Đôi \(p)"
        case .highCard:
            let hi = primaryRanks.first?.displayFace ?? ""
            return "Mậu thầu \(hi)"
        }
    }
}

/// Fast, zero-allocation exact poker hand evaluator for 5, 6, or 7 cards.
public enum HandEvaluator {
    private static let straightHighTable: [UInt16: UInt8] = {
        var table = [UInt16: UInt8]()
        table.reserveCapacity(8192)
        for mask in 0..<8192 {
            let m = UInt16(mask)
            var found: UInt8 = 0
            var high = 14
            while high >= 6 {
                let window = UInt16(0x1F) << (high - 6)
                if (m & window) == window {
                    found = UInt8(high)
                    break
                }
                high -= 1
            }
            if found == 0 && (m & 0x100F) == 0x100F {
                found = 5
            }
            table[m] = found
        }
        return table
    }()

    @inline(__always)
    private static func straightHigh(forMask mask: UInt16) -> UInt32 {
        var high: UInt32 = 14
        while high >= 6 {
            let window = UInt16(0x1F) << Int(high - 6)
            if (mask & window) == window {
                return high
            }
            high -= 1
        }
        if (mask & 0x100F) == 0x100F {
            return 5
        }
        return 0
    }

    @inline(__always)
    private static func topRanks(fromMask mask: UInt16, count: Int) -> (UInt32, UInt32, UInt32, UInt32, UInt32) {
        var out: (UInt32, UInt32, UInt32, UInt32, UInt32) = (0, 0, 0, 0, 0)
        var picked = 0
        var bit = 12
        while bit >= 0 && picked < count {
            if (mask & (UInt16(1) << bit)) != 0 {
                let rankVal = UInt32(bit + 2)
                switch picked {
                case 0: out.0 = rankVal
                case 1: out.1 = rankVal
                case 2: out.2 = rankVal
                case 3: out.3 = rankVal
                case 4: out.4 = rankVal
                default: break
                }
                picked += 1
            }
            bit -= 1
        }
        return out
    }

    @inline(__always)
    private static func encode(
        category: UInt32,
        k1: UInt32 = 0,
        k2: UInt32 = 0,
        k3: UInt32 = 0,
        k4: UInt32 = 0,
        k5: UInt32 = 0
    ) -> UInt32 {
        (category << 20) | (k1 << 16) | (k2 << 12) | (k3 << 8) | (k4 << 4) | k5
    }

    /// Evaluates 5 to 7 cards into a canonical `EvaluatedHand` with exact kicker tie-breaking.
    public static func evaluate(_ cards: [Card]) -> EvaluatedHand {
        precondition(cards.count >= 5 && cards.count <= 7, "HandEvaluator requires 5 to 7 cards")
        let score = evaluateFastScore(cards)
        let catRaw = UInt8((score >> 20) & 0xF)
        let category = HandCategory(rawValue: catRaw) ?? .highCard
        var ranks: [Rank] = []
        for shift in [16, 12, 8, 4, 0] {
            let val = UInt8((score >> shift) & 0xF)
            if val >= 2, let rank = Rank(rawValue: val) {
                ranks.append(rank)
            }
        }
        return EvaluatedHand(score: score, category: category, primaryRanks: ranks)
    }

    /// Fast score evaluation for arbitrary 5..7 card array.
    @inline(__always)
    public static func evaluateFastScore(_ cards: [Card]) -> UInt32 {
        var suitMask0: UInt16 = 0
        var suitMask1: UInt16 = 0
        var suitMask2: UInt16 = 0
        var suitMask3: UInt16 = 0
        var suitCount0: Int = 0
        var suitCount1: Int = 0
        var suitCount2: Int = 0
        var suitCount3: Int = 0
        var allMask: UInt16 = 0

        // Rank counts packed into 13 3-bit slots inside a single UInt64 (0..7 per rank).
        var rankCountsPacked: UInt64 = 0

        for card in cards {
            let id = Int(card.id)
            let rankIdx = id >> 2
            let suitIdx = id & 3
            let bit = UInt16(1) << rankIdx
            allMask |= bit
            rankCountsPacked += UInt64(1) << (rankIdx * 3)

            switch suitIdx {
            case 0: suitMask0 |= bit; suitCount0 += 1
            case 1: suitMask1 |= bit; suitCount1 += 1
            case 2: suitMask2 |= bit; suitCount2 += 1
            default: suitMask3 |= bit; suitCount3 += 1
            }
        }

        return evaluateMasks(
            allMask: allMask,
            suitMask0: suitMask0, suitCount0: suitCount0,
            suitMask1: suitMask1, suitCount1: suitCount1,
            suitMask2: suitMask2, suitCount2: suitCount2,
            suitMask3: suitMask3, suitCount3: suitCount3,
            rankCountsPacked: rankCountsPacked
        )
    }

    /// Zero-allocation fixed 7-card evaluator using raw card IDs `0..<52` for Monte Carlo loops.
    @inline(__always)
    public static func evaluate7CardIDs(
        _ c0: UInt8, _ c1: UInt8, _ c2: UInt8, _ c3: UInt8, _ c4: UInt8, _ c5: UInt8, _ c6: UInt8
    ) -> UInt32 {
        var suitMask0: UInt16 = 0
        var suitMask1: UInt16 = 0
        var suitMask2: UInt16 = 0
        var suitMask3: UInt16 = 0
        var suitCount0: Int = 0
        var suitCount1: Int = 0
        var suitCount2: Int = 0
        var suitCount3: Int = 0
        var allMask: UInt16 = 0
        var rankCountsPacked: UInt64 = 0

        @inline(__always)
        func addCard(_ raw: UInt8) {
            let id = Int(raw)
            let rankIdx = id >> 2
            let suitIdx = id & 3
            let bit = UInt16(1) << rankIdx
            allMask |= bit
            rankCountsPacked += UInt64(1) << (rankIdx * 3)
            switch suitIdx {
            case 0: suitMask0 |= bit; suitCount0 += 1
            case 1: suitMask1 |= bit; suitCount1 += 1
            case 2: suitMask2 |= bit; suitCount2 += 1
            default: suitMask3 |= bit; suitCount3 += 1
            }
        }

        addCard(c0)
        addCard(c1)
        addCard(c2)
        addCard(c3)
        addCard(c4)
        addCard(c5)
        addCard(c6)

        return evaluateMasks(
            allMask: allMask,
            suitMask0: suitMask0, suitCount0: suitCount0,
            suitMask1: suitMask1, suitCount1: suitCount1,
            suitMask2: suitMask2, suitCount2: suitCount2,
            suitMask3: suitMask3, suitCount3: suitCount3,
            rankCountsPacked: rankCountsPacked
        )
    }

    @inline(__always)
    private static func evaluateMasks(
        allMask: UInt16,
        suitMask0: UInt16, suitCount0: Int,
        suitMask1: UInt16, suitCount1: Int,
        suitMask2: UInt16, suitCount2: Int,
        suitMask3: UInt16, suitCount3: Int,
        rankCountsPacked: UInt64
    ) -> UInt32 {
        // 1. Check Flush & Straight Flush / Royal Flush
        var flushMask: UInt16 = 0
        if suitCount0 >= 5 { flushMask = suitMask0 }
        else if suitCount1 >= 5 { flushMask = suitMask1 }
        else if suitCount2 >= 5 { flushMask = suitMask2 }
        else if suitCount3 >= 5 { flushMask = suitMask3 }

        if flushMask != 0 {
            let sfHigh = straightHigh(forMask: flushMask)
            if sfHigh == 14 {
                return encode(category: 9, k1: 14)
            } else if sfHigh > 0 {
                return encode(category: 8, k1: sfHigh)
            }
        }

        // 2. Scan rank frequencies top-down (Ace down to 2)
        var quadRank: UInt32 = 0
        var trips1: UInt32 = 0
        var trips2: UInt32 = 0
        var pair1: UInt32 = 0
        var pair2: UInt32 = 0

        var idx = 12
        while idx >= 0 {
            let count = (rankCountsPacked >> (idx * 3)) & 0x7
            if count > 1 {
                let rankVal = UInt32(idx + 2)
                if count == 4 {
                    if quadRank == 0 { quadRank = rankVal }
                } else if count == 3 {
                    if trips1 == 0 { trips1 = rankVal }
                    else if trips2 == 0 { trips2 = rankVal }
                } else if count == 2 {
                    if pair1 == 0 { pair1 = rankVal }
                    else if pair2 == 0 { pair2 = rankVal }
                }
            }
            idx -= 1
        }

        // 3. Four of a Kind
        if quadRank > 0 {
            let quadBit = UInt16(1) << Int(quadRank - 2)
            let kickers = topRanks(fromMask: allMask & ~quadBit, count: 1)
            return encode(category: 7, k1: quadRank, k2: kickers.0)
        }

        // 4. Full House (handle 2 trips on 7-card board as well as trips + pair)
        if trips1 > 0 && (pair1 > 0 || trips2 > 0) {
            let bestPair = max(pair1, trips2)
            return encode(category: 6, k1: trips1, k2: bestPair)
        }

        // 5. Flush
        if flushMask != 0 {
            let f = topRanks(fromMask: flushMask, count: 5)
            return encode(category: 5, k1: f.0, k2: f.1, k3: f.2, k4: f.3, k5: f.4)
        }

        // 6. Straight
        let stHigh = straightHigh(forMask: allMask)
        if stHigh > 0 {
            return encode(category: 4, k1: stHigh)
        }

        // 7. Three of a Kind
        if trips1 > 0 {
            let tripsBit = UInt16(1) << Int(trips1 - 2)
            let k = topRanks(fromMask: allMask & ~tripsBit, count: 2)
            return encode(category: 3, k1: trips1, k2: k.0, k3: k.1)
        }

        // 8. Two Pair
        if pair1 > 0 && pair2 > 0 {
            let pairBits = (UInt16(1) << Int(pair1 - 2)) | (UInt16(1) << Int(pair2 - 2))
            let k = topRanks(fromMask: allMask & ~pairBits, count: 1)
            return encode(category: 2, k1: pair1, k2: pair2, k3: k.0)
        }

        // 9. One Pair
        if pair1 > 0 {
            let pairBit = UInt16(1) << Int(pair1 - 2)
            let k = topRanks(fromMask: allMask & ~pairBit, count: 3)
            return encode(category: 1, k1: pair1, k2: k.0, k3: k.1, k4: k.2)
        }

        // 10. High Card
        let h = topRanks(fromMask: allMask, count: 5)
        return encode(category: 0, k1: h.0, k2: h.1, k3: h.2, k4: h.3, k5: h.4)
    }
}
