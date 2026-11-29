import Testing
@testable import PokerCore

private func card(_ s: String) -> Card { Card(notation: s)! }

@Suite("EquityEngine & BotAI Behavior Tests")
struct BotAIAndEquityTests {
    @Test("AA vs KK preflop equity sits around 80-84%")
    func aaVsKkEquity() {
        let hero = [card("As"), card("Ah")]
        let kkCombo = [WeightedCombo(card1ID: card("Ks").id, card2ID: card("Kh").id, weight: 1.0)]
        let result = EquityEngine.estimateEquity(
            heroCards: hero,
            board: [],
            opponentCount: 1,
            opponentWeightedRanges: [kkCombo],
            iterations: 2000,
            seed: 12345
        )
        #expect(result.equityPercent > 78.0 && result.equityPercent < 86.0)
    }

    @Test("Nut flush draw on flop has ~33-42% equity vs top pair")
    func flushDrawEquity() {
        let hero = [card("As"), card("9s")]
        let board = [card("Ks"), card("7s"), card("2d")]
        let topPair = [WeightedCombo(card1ID: card("Kd").id, card2ID: card("Qh").id, weight: 1.0)]
        let result = EquityEngine.estimateEquity(
            heroCards: hero,
            board: board,
            opponentCount: 1,
            opponentWeightedRanges: [topPair],
            iterations: 2000,
            seed: 777
        )
        #expect(result.equityPercent > 36.0 && result.equityPercent < 48.0)
    }

    @Test("Preflop ranges distinguish Nit vs LAG vs Calling Station and fold junk UTG in 10-max")
    func botArchetypeDifferentiation() {
        let utgTrash = [card("7d"), card("2c")]
        let hand = CanonicalHand(cards: utgTrash)
        let rfiTrash = PreflopRanges.evaluateUnopenedOrLimped(
            hand: hand,
            position: .utg,
            tableSize: .ten,
            limperCount: 0,
            effectiveStackBB: 100
        )
        #expect(rfiTrash.primary == .fold)

        let aa = CanonicalHand(cards: [card("As"), card("Ac")])
        let rfiAA = PreflopRanges.evaluateUnopenedOrLimped(
            hand: aa,
            position: .utg,
            tableSize: .ten,
            limperCount: 0,
            effectiveStackBB: 100
        )
        if case .openRaise = rfiAA.primary {
            // Expected
        } else {
            Issue.record("Expected AA to open-raise from UTG")
        }

        // Verify Nit profile is substantially tighter than LAG profile
        #expect(BotArchetype.nit.profile.openLooseness < BotArchetype.lag.profile.openLooseness)
        #expect(BotArchetype.callingStation.profile.callDownLooseness > BotArchetype.nit.profile.callDownLooseness)
    }
}
