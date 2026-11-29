import Testing
@testable import PokerCore

@Suite("PotManager Tests")
struct PotManagerTests {
    @Test("Builds main pot and multiple side pots with unequal all-ins and dead money")
    func sidePotsWithDeadMoney() {
        // Seat 0: all-in 100
        // Seat 1: all-in 300
        // Seat 2: bet 500
        // Seat 3: folded after putting in 150
        let contribs: [Int: Int] = [0: 100, 1: 300, 2: 500, 3: 150]
        let folded: Set<Int> = [3]

        let pots = PotManager.buildPots(contributions: contribs, foldedSeats: folded)
        #expect(pots.count == 3)
        // Level 100: 4 players * 100 = 400 (eligible: 0, 1, 2)
        #expect(pots[0].amount == 400)
        #expect(pots[0].eligibleSeatIds == [0, 1, 2])
        // Level 150: seats 1,2,3 contribute 50 = 150; Level 300: seats 1,2 contribute 150 = 300 -> merged for [1, 2] = 450
        #expect(pots[1].amount == 450)
        #expect(pots[1].eligibleSeatIds == [1, 2])
        // Level 500: seat 2 alone contributes 200 -> 200 for [2]
        #expect(pots[2].amount == 200)
        #expect(pots[2].eligibleSeatIds == [2])

        let total = pots.reduce(0) { $0 + $1.amount }
        #expect(total == 1050)
    }

    @Test("Splits ties evenly and awards odd chip clockwise left of Button")
    func splitPotOddChip() {
        let pots = [PotSlice(amount: 105, eligibleSeatIds: [2, 5])]
        let scores: [Int: UInt32] = [2: 500_000, 5: 500_000]
        // Left of BTN order puts seat 5 first, then seat 2
        let awards = PotManager.resolveShowdown(
            pots: pots,
            handScores: scores,
            seatOrderFromLeftOfButton: [5, 6, 0, 1, 2, 3, 4]
        )
        #expect(awards.count == 1)
        #expect(awards[0].payoutsBySeat[5] == 53)
        #expect(awards[0].payoutsBySeat[2] == 52)
    }
}
