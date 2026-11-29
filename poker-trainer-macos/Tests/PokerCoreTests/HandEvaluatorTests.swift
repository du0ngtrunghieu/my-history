import Testing
@testable import PokerCore

private func c(_ notation: String) -> Card {
    Card(notation: notation)!
}

@Suite("HandEvaluator Tests")
struct HandEvaluatorTests {
    @Test("Evaluates all 10 categories and ranks them strictly in order")
    func categoryRankingOrder() {
        let highCard = HandEvaluator.evaluate([c("As"), c("Kd"), c("9c"), c("6h"), c("2d"), c("4s"), c("7c")])
        let onePair = HandEvaluator.evaluate([c("As"), c("Ad"), c("9c"), c("6h"), c("2d"), c("4s"), c("7c")])
        let twoPair = HandEvaluator.evaluate([c("As"), c("Ad"), c("9c"), c("9h"), c("2d"), c("4s"), c("7c")])
        let trips = HandEvaluator.evaluate([c("As"), c("Ad"), c("Ac"), c("9h"), c("2d"), c("4s"), c("7c")])
        let straight = HandEvaluator.evaluate([c("9s"), c("8d"), c("7c"), c("6h"), c("5d"), c("2s"), c("Kc")])
        let flush = HandEvaluator.evaluate([c("As"), c("Js"), c("8s"), c("4s"), c("2s"), c("Kd"), c("9h")])
        let fullHouse = HandEvaluator.evaluate([c("Ks"), c("Kd"), c("Kc"), c("4h"), c("4d"), c("2s"), c("9c")])
        let quads = HandEvaluator.evaluate([c("Qs"), c("Qd"), c("Qc"), c("Qh"), c("2d"), c("As"), c("7c")])
        let straightFlush = HandEvaluator.evaluate([c("9h"), c("8h"), c("7h"), c("6h"), c("5h"), c("As"), c("Kd")])
        let royalFlush = HandEvaluator.evaluate([c("As"), c("Ks"), c("Qs"), c("Js"), c("Ts"), c("2d"), c("3c")])

        #expect(highCard.category == .highCard)
        #expect(onePair.category == .onePair)
        #expect(twoPair.category == .twoPair)
        #expect(trips.category == .threeOfAKind)
        #expect(straight.category == .straight)
        #expect(flush.category == .flush)
        #expect(fullHouse.category == .fullHouse)
        #expect(quads.category == .fourOfAKind)
        #expect(straightFlush.category == .straightFlush)
        #expect(royalFlush.category == .royalFlush)

        let ordered = [highCard, onePair, twoPair, trips, straight, flush, fullHouse, quads, straightFlush, royalFlush]
        for i in 0..<(ordered.count - 1) {
            #expect(ordered[i] < ordered[i + 1])
        }
    }

    @Test("Wheel straight A-2-3-4-5 ranks below 2-3-4-5-6")
    func wheelStraightHandling() {
        let wheel = HandEvaluator.evaluate([c("As"), c("2d"), c("3c"), c("4h"), c("5s"), c("Kd"), c("9c")])
        let sixHigh = HandEvaluator.evaluate([c("2s"), c("3d"), c("4c"), c("5h"), c("6s"), c("Kd"), c("9c")])
        #expect(wheel.category == .straight)
        #expect(wheel.primaryRanks.first == .five)
        #expect(sixHigh.category == .straight)
        #expect(sixHigh.primaryRanks.first == .six)
        #expect(wheel < sixHigh)
    }

    @Test("Two trips on 7-card board pick highest trips + second trips as pair for Full House")
    func twoTripsFullHouse() {
        let fh = HandEvaluator.evaluate([c("Ks"), c("Kd"), c("Kc"), c("Qh"), c("Qd"), c("Qc"), c("2s")])
        #expect(fh.category == .fullHouse)
        #expect(fh.primaryRanks == [.king, .queen])
    }

    @Test("Exact kicker tie-breaking and split ties")
    func kickerTieBreaking() {
        let ak = HandEvaluator.evaluate([c("As"), c("Kd"), c("9c"), c("9h"), c("5s"), c("2d"), c("3c")])
        let aq = HandEvaluator.evaluate([c("As"), c("Qd"), c("9c"), c("9h"), c("5s"), c("2d"), c("3c")])
        let akTie = HandEvaluator.evaluate([c("Ah"), c("Kc"), c("9d"), c("9s"), c("5c"), c("2h"), c("3d")])
        #expect(aq < ak)
        #expect(ak.score == akTie.score)
    }
}
