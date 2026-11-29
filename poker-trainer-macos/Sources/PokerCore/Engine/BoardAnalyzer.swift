import Foundation

public enum StraightConnectivity: String, Sendable, Codable {
    case none = "Rời rạc"
    case low = "Ít kết nối"
    case medium = "Kết nối trung bình"
    case high = "Rất nhiều sảnh"
}

public struct BoardTexture: Sendable, Equatable {
    public let wetness: Double // 0.0 (super dry) ... 1.0 (very wet)
    public let isPaired: Bool
    public let isTripsOnBoard: Bool
    public let isMonotone: Bool
    public let isTwoTone: Bool
    public let isRainbow: Bool
    public let fourFlushOnBoard: Bool
    public let fourStraightOnBoard: Bool
    public let straightConnectivity: StraightConnectivity
    public let highCard: Rank
    public let tagsVietnamese: [String]
}

public enum MadeHandDetail: Int, Sendable, Comparable {
    case air = 0
    case overcards = 1
    case underPair = 2
    case bottomPair = 3
    case middlePair = 4
    case topPairWeakKicker = 5
    case topPairGoodKicker = 6
    case overPair = 7
    case twoPair = 8
    case trips = 9
    case set = 10
    case straight = 11
    case flush = 12
    case fullHouse = 13
    case quads = 14
    case straightFlush = 15

    public static func < (lhs: MadeHandDetail, rhs: MadeHandDetail) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    public var vietnameseName: String {
        switch self {
        case .air: "Bài rác (Chưa dính mặt)"
        case .overcards: "2 lá Overcards"
        case .underPair: "Đôi nhỏ dưới mặt (Underpair)"
        case .bottomPair: "Đôi đáy (Bottom Pair)"
        case .middlePair: "Đôi giữa (Middle Pair)"
        case .topPairWeakKicker: "Top Pair kicker yếu"
        case .topPairGoodKicker: "Top Pair kicker mạnh (TPTK/Good)"
        case .overPair: "Overpair (Đôi lớn hơn bài chung)"
        case .twoPair: "Hai đôi (Two Pair)"
        case .trips: "Sám cô (Trips)"
        case .set: "Bộ ba (Set — cực kín)"
        case .straight: "Sảnh (Straight)"
        case .flush: "Thùng (Flush)"
        case .fullHouse: "Cù lũ (Full House)"
        case .quads: "Tứ quý (Quads)"
        case .straightFlush: "Thùng phá sảnh"
        }
    }
}

public struct DrawInfo: Sendable, Equatable {
    public let hasNutFlushDraw: Bool
    public let hasFlushDraw: Bool
    public let hasOESD: Bool
    public let hasDoubleGutshot: Bool
    public let hasGutshot: Bool
    public let hasBackdoorFlush: Bool
    public let hasBackdoorStraight: Bool
    public let overcardCount: Int
    public let estimatedOuts: Int
    public let isComboDraw: Bool
    public let descriptionsVietnamese: [String]
}

public struct PostflopSituation: Sendable {
    public let texture: BoardTexture
    public let evaluated: EvaluatedHand
    public let madeDetail: MadeHandDetail
    public let draws: DrawInfo
}

/// Analyzes community card texture, made hand strength relative to the board, and outs/draws.
public enum BoardAnalyzer {
    public static func analyzeBoard(_ board: [Card]) -> BoardTexture {
        guard !board.isEmpty else {
            return BoardTexture(
                wetness: 0,
                isPaired: false,
                isTripsOnBoard: false,
                isMonotone: false,
                isTwoTone: false,
                isRainbow: true,
                fourFlushOnBoard: false,
                fourStraightOnBoard: false,
                straightConnectivity: .none,
                highCard: .two,
                tagsVietnamese: []
            )
        }

        var rankCounts: [Rank: Int] = [:]
        var suitCounts: [Suit: Int] = [:]
        for card in board {
            rankCounts[card.rank, default: 0] += 1
            suitCounts[card.suit, default: 0] += 1
        }

        let maxSameRank = rankCounts.values.max() ?? 1
        let isPaired = maxSameRank >= 2
        let isTrips = maxSameRank >= 3
        let maxSuit = suitCounts.values.max() ?? 1
        let isMonotone = maxSuit >= 3 && board.count == 3 || maxSuit >= 4
        let isTwoTone = maxSuit == 2 && !isMonotone
        let isRainbow = maxSuit == 1
        let fourFlushOnBoard = maxSuit >= 4

        let uniqueRanks = Set(board.map { Int($0.rank.rawValue) })
        let sortedRanks = uniqueRanks.sorted()

        var maxIn5Window = 1
        for start in 1...10 {
            var count = 0
            for r in start..<(start + 5) {
                let effective = (r == 1) ? 14 : r
                if uniqueRanks.contains(effective) {
                    count += 1
                }
            }
            maxIn5Window = max(maxIn5Window, count)
        }
        let fourStraightOnBoard = maxIn5Window >= 4

        var closeGaps = 0
        if sortedRanks.count >= 2 {
            for i in 0..<(sortedRanks.count - 1) {
                let diff = sortedRanks[i + 1] - sortedRanks[i]
                if diff <= 2 { closeGaps += 1 }
            }
        }

        let connectivity: StraightConnectivity
        if maxIn5Window >= 3 && closeGaps >= 2 {
            connectivity = .high
        } else if maxIn5Window >= 3 || closeGaps >= 1 {
            connectivity = .medium
        } else if sortedRanks.count >= 2 && (sortedRanks.last! - sortedRanks.first! <= 5) {
            connectivity = .low
        } else {
            connectivity = .none
        }

        var wetness = 0.15
        if isMonotone { wetness += 0.35 }
        else if isTwoTone { wetness += 0.20 }
        switch connectivity {
        case .high: wetness += 0.35
        case .medium: wetness += 0.20
        case .low: wetness += 0.08
        case .none: break
        }
        if isPaired { wetness -= 0.12 }
        wetness = min(1.0, max(0.0, wetness))

        var tags: [String] = []
        if wetness >= 0.62 {
            tags.append("Mặt ướt (Wet)")
        } else if wetness <= 0.30 {
            tags.append("Mặt khô (Dry)")
        } else {
            tags.append("Mặt trung tính")
        }

        if fourFlushOnBoard {
            tags.append("4 lá đồng chất trên bàn")
        } else if isMonotone {
            tags.append("Đồng chất (Monotone)")
        } else if isTwoTone {
            tags.append("2 lá đồng chất")
        } else if isRainbow {
            tags.append("Cầu vồng (Rainbow)")
        }

        if isTrips {
            tags.append("Bàn có Sám")
        } else if isPaired {
            tags.append("Bàn có đôi (Paired)")
        }

        if fourStraightOnBoard {
            tags.append("4 lá sảnh trên bàn")
        } else if connectivity == .high {
            tags.append("Rất dễ nối sảnh")
        } else if connectivity == .medium {
            tags.append("Có cửa nối sảnh")
        }

        let highCard = board.map(\.rank).max() ?? .two

        return BoardTexture(
            wetness: wetness,
            isPaired: isPaired,
            isTripsOnBoard: isTrips,
            isMonotone: isMonotone,
            isTwoTone: isTwoTone,
            isRainbow: isRainbow,
            fourFlushOnBoard: fourFlushOnBoard,
            fourStraightOnBoard: fourStraightOnBoard,
            straightConnectivity: connectivity,
            highCard: highCard,
            tagsVietnamese: tags
        )
    }

    public static func analyze(holeCards: [Card], board: [Card]) -> PostflopSituation {
        let texture = analyzeBoard(board)
        let allCards = holeCards + board
        let evaluated = HandEvaluator.evaluate(allCards)
        let madeDetail = classifyMadeHand(holeCards: holeCards, board: board, evaluated: evaluated)
        let draws = analyzeDraws(holeCards: holeCards, board: board, madeDetail: madeDetail)

        return PostflopSituation(
            texture: texture,
            evaluated: evaluated,
            madeDetail: madeDetail,
            draws: draws
        )
    }

    private static func classifyMadeHand(holeCards: [Card], board: [Card], evaluated: EvaluatedHand) -> MadeHandDetail {
        guard holeCards.count == 2, board.count >= 3 else { return .air }
        let c0 = holeCards[0]
        let c1 = holeCards[1]
        let isPocketPair = c0.rank == c1.rank

        var boardRankCounts: [Rank: Int] = [:]
        for card in board {
            boardRankCounts[card.rank, default: 0] += 1
        }
        let sortedBoardRanks = board.map(\.rank).sorted(by: >)
        let topBoard = sortedBoardRanks[0]
        let secondBoard = sortedBoardRanks.count > 1 ? sortedBoardRanks[1] : topBoard

        switch evaluated.category {
        case .royalFlush, .straightFlush:
            return .straightFlush
        case .fourOfAKind:
            return .quads
        case .fullHouse:
            return .fullHouse
        case .flush:
            return .flush
        case .straight:
            return .straight
        case .threeOfAKind:
            let tripsRank = evaluated.primaryRanks.first ?? topBoard
            if isPocketPair && c0.rank == tripsRank {
                return .set
            }
            return .trips
        case .twoPair:
            // Distinguish true two pair using hole cards vs 1 pair + board pair
            let holeHits = (boardRankCounts[c0.rank] ?? 0) + (c0.rank != c1.rank ? (boardRankCounts[c1.rank] ?? 0) : 0)
            if isPocketPair && (boardRankCounts.values.max() ?? 1) >= 2 {
                if c0.rank > topBoard { return .overPair }
                if c0.rank > secondBoard { return .middlePair }
                return .underPair
            }
            if holeHits >= 2 {
                return .twoPair
            }
            // Paired board + 1 hole pair
            let pairedHoleRank = (boardRankCounts[c0.rank] ?? 0) > 0 ? c0.rank : c1.rank
            let kicker = pairedHoleRank == c0.rank ? c1.rank : c0.rank
            if pairedHoleRank == topBoard {
                return kicker >= .ten ? .topPairGoodKicker : .topPairWeakKicker
            }
            if pairedHoleRank >= secondBoard {
                return .middlePair
            }
            return .bottomPair

        case .onePair:
            if isPocketPair {
                if c0.rank > topBoard {
                    return .overPair
                } else if c0.rank > secondBoard {
                    return .middlePair
                } else {
                    return .underPair
                }
            }
            let pairRank = evaluated.primaryRanks.first ?? .two
            if (boardRankCounts[pairRank] ?? 0) >= 2 {
                // Only board is paired
                if c0.rank > topBoard && c1.rank > topBoard {
                    return .overcards
                }
                return .air
            }
            let kicker = (c0.rank == pairRank) ? c1.rank : c0.rank
            if pairRank == topBoard {
                return kicker >= .jack ? .topPairGoodKicker : .topPairWeakKicker
            } else if pairRank >= secondBoard {
                return .middlePair
            } else {
                return .bottomPair
            }

        case .highCard:
            if c0.rank > topBoard && c1.rank > topBoard {
                return .overcards
            }
            return .air
        }
    }

    private static func analyzeDraws(holeCards: [Card], board: [Card], madeDetail: MadeHandDetail) -> DrawInfo {
        guard holeCards.count == 2, board.count >= 3 && board.count < 5 else {
            return DrawInfo(
                hasNutFlushDraw: false,
                hasFlushDraw: false,
                hasOESD: false,
                hasDoubleGutshot: false,
                hasGutshot: false,
                hasBackdoorFlush: false,
                hasBackdoorStraight: false,
                overcardCount: 0,
                estimatedOuts: 0,
                isComboDraw: false,
                descriptionsVietnamese: []
            )
        }

        let combined = holeCards + board
        var suitCounts: [Suit: Int] = [:]
        var heroSuits: [Suit: [Rank]] = [:]
        for card in combined {
            suitCounts[card.suit, default: 0] += 1
        }
        for card in holeCards {
            heroSuits[card.suit, default: []].append(card.rank)
        }

        var hasFlushDraw = false
        var hasNutFlushDraw = false
        var hasBackdoorFlush = false

        for (suit, count) in suitCounts {
            let heroHasSuit = !(heroSuits[suit]?.isEmpty ?? true)
            if count == 4 && heroHasSuit {
                hasFlushDraw = true
                // Check if hero has highest missing card of that suit (Ace or King if Ace on board)
                let boardHasAceOfSuit = board.contains { $0.suit == suit && $0.rank == .ace }
                let heroRanks = heroSuits[suit] ?? []
                if heroRanks.contains(.ace) || (boardHasAceOfSuit && heroRanks.contains(.king)) {
                    hasNutFlushDraw = true
                }
            } else if board.count == 3 && count == 3 && (heroSuits[suit]?.count ?? 0) >= 1 {
                hasBackdoorFlush = true
            }
        }

        // Exact straight-outs counting by checking every unseen rank 2..A
        let existingRanks = Set(combined.map { Int($0.rank.rawValue) })
        let boardRanks = Set(board.map { Int($0.rank.rawValue) })

        func formsStraight(_ ranks: Set<Int>) -> Bool {
            for start in 1...10 {
                var ok = true
                for offset in 0..<5 {
                    let target = (start + offset == 1) ? 14 : (start + offset)
                    if !ranks.contains(target) {
                        ok = false
                        break
                    }
                }
                if ok { return true }
            }
            return false
        }

        var straightMakingRanks = 0
        if madeDetail < .straight {
            for r in 2...14 where !existingRanks.contains(r) {
                var test = existingRanks
                test.insert(r)
                var boardOnlyTest = boardRanks
                boardOnlyTest.insert(r)
                // Only count if hero actually participates (not just board straight)
                if formsStraight(test) && (!formsStraight(boardOnlyTest) || holeCards.contains { Int($0.rank.rawValue) == r }) {
                    straightMakingRanks += 1
                }
            }
        }

        let hasOESD = straightMakingRanks >= 2 && straightMakingRanks == 2 // 2 ranks = 8 outs
        let hasDoubleGutshot = straightMakingRanks >= 2 && !hasOESD
        let hasGutshot = straightMakingRanks == 1

        // Check simple backdoor straight on flop
        var hasBackdoorStraight = false
        if board.count == 3 && straightMakingRanks == 0 && madeDetail < .straight {
            let vals = Set(combined.map { Int($0.rank.rawValue) })
            for start in 2...10 {
                let hits = (start..<(start + 5)).filter { vals.contains($0) }.count
                if hits >= 3 {
                    hasBackdoorStraight = true
                    break
                }
            }
        }

        let topBoard = board.map(\.rank).max() ?? .two
        var overcards = 0
        if madeDetail <= .overcards {
            if holeCards[0].rank > topBoard { overcards += 1 }
            if holeCards[1].rank > topBoard && holeCards[1].rank != holeCards[0].rank { overcards += 1 }
        }

        // Outs estimation avoiding double-counting flush + straight cards
        var outs = 0
        if hasFlushDraw { outs += 9 }
        if straightMakingRanks >= 2 {
            outs += hasFlushDraw ? 6 : 8
        } else if straightMakingRanks == 1 {
            outs += hasFlushDraw ? 3 : 4
        }
        if overcards > 0 && madeDetail < .underPair {
            outs += overcards * 2 // Discounted slightly for reverse implied odds
        }

        let isComboDraw = hasFlushDraw && straightMakingRanks >= 1

        var descriptions: [String] = []
        if hasNutFlushDraw {
            descriptions.append("Chờ Thùng Chúa (Nut Flush Draw - 9 outs)")
        } else if hasFlushDraw {
            descriptions.append("Chờ Thùng (Flush Draw - 9 outs)")
        }
        if straightMakingRanks >= 2 {
            descriptions.append("Chờ Sảnh 2 đầu (OESD - 8 outs)")
        } else if hasGutshot {
            descriptions.append("Chờ Sảnh lọt khe (Gutshot - 4 outs)")
        }
        if overcards == 2 && madeDetail <= .overcards {
            descriptions.append("2 Overcards (~4-6 outs)")
        } else if overcards == 1 && madeDetail <= .overcards {
            descriptions.append("1 Overcard (~2-3 outs)")
        }
        if hasBackdoorFlush && !hasFlushDraw {
            descriptions.append("Cửa phụ Thùng (Backdoor)")
        }
        if hasBackdoorStraight && straightMakingRanks == 0 {
            descriptions.append("Cửa phụ Sảnh (Backdoor)")
        }

        return DrawInfo(
            hasNutFlushDraw: hasNutFlushDraw,
            hasFlushDraw: hasFlushDraw,
            hasOESD: hasOESD,
            hasDoubleGutshot: hasDoubleGutshot,
            hasGutshot: hasGutshot,
            hasBackdoorFlush: hasBackdoorFlush,
            hasBackdoorStraight: hasBackdoorStraight,
            overcardCount: overcards,
            estimatedOuts: outs,
            isComboDraw: isComboDraw,
            descriptionsVietnamese: descriptions
        )
    }
}
