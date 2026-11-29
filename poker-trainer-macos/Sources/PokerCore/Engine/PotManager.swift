import Foundation

public struct PotSlice: Codable, Sendable, Equatable, Identifiable {
    public var id: String {
        "\(amount)-\(eligibleSeatIds.map(String.init).joined(separator: ","))"
    }

    public let amount: Int
    public let eligibleSeatIds: [Int]

    public init(amount: Int, eligibleSeatIds: [Int]) {
        self.amount = amount
        self.eligibleSeatIds = eligibleSeatIds
    }
}

public struct PotAward: Sendable, Equatable {
    public let potSlice: PotSlice
    public let winnerSeatIds: [Int]
    public let payoutsBySeat: [Int: Int]

    public init(potSlice: PotSlice, winnerSeatIds: [Int], payoutsBySeat: [Int: Int]) {
        self.potSlice = potSlice
        self.winnerSeatIds = winnerSeatIds
        self.payoutsBySeat = payoutsBySeat
    }
}

/// Exact NLHE main-pot + side-pot builder and showdown distributor (including ties and odd-chip rule).
public enum PotManager {
    /// Builds main and side pots from each seat's total chip contribution across the hand.
    /// Dead money from folded players is properly included in every pot slice up to their cap,
    /// and slices with identical eligible non-folded seats are merged.
    public static func buildPots(
        contributions: [Int: Int],
        foldedSeats: Set<Int>
    ) -> [PotSlice] {
        let positiveContribs = contributions.filter { $0.value > 0 }
        guard !positiveContribs.isEmpty else { return [] }

        let levels = Array(Set(positiveContribs.values)).sorted()
        var slices: [PotSlice] = []
        var prevLevel = 0

        for level in levels {
            let delta = level - prevLevel
            guard delta > 0 else { continue }

            var sliceAmount = 0
            var eligible: [Int] = []
            for (seat, contrib) in positiveContribs where contrib >= level {
                sliceAmount += delta
                if !foldedSeats.contains(seat) {
                    eligible.append(seat)
                }
            }

            eligible.sort()
            if sliceAmount > 0 {
                if let last = slices.last, last.eligibleSeatIds == eligible {
                    slices[slices.count - 1] = PotSlice(
                        amount: last.amount + sliceAmount,
                        eligibleSeatIds: eligible
                    )
                } else {
                    slices.append(PotSlice(amount: sliceAmount, eligibleSeatIds: eligible))
                }
            }
            prevLevel = level
        }

        // Edge case: if a slice has 0 eligible (e.g., everyone folded above some level), roll into previous slice.
        if slices.count > 1 {
            var cleaned: [PotSlice] = []
            for slice in slices {
                if slice.eligibleSeatIds.isEmpty, let last = cleaned.last {
                    cleaned[cleaned.count - 1] = PotSlice(
                        amount: last.amount + slice.amount,
                        eligibleSeatIds: last.eligibleSeatIds
                    )
                } else {
                    cleaned.append(slice)
                }
            }
            return cleaned
        }

        return slices
    }

    /// Resolves each pot slice among its eligible contenders.
    /// Odd chips are awarded 1 chip at a time clockwise starting from the first winner left of the Button.
    public static func resolveShowdown(
        pots: [PotSlice],
        handScores: [Int: UInt32],
        seatOrderFromLeftOfButton: [Int]
    ) -> [PotAward] {
        var awards: [PotAward] = []

        for pot in pots {
            let contenders = pot.eligibleSeatIds.filter { handScores[$0] != nil }
            guard !contenders.isEmpty else { continue }

            let bestScore = contenders.compactMap { handScores[$0] }.max() ?? 0
            let winners = contenders.filter { handScores[$0] == bestScore }

            let baseShare = pot.amount / winners.count
            let remainder = pot.amount % winners.count

            var payouts: [Int: Int] = [:]
            for w in winners {
                payouts[w] = baseShare
            }

            if remainder > 0 {
                let orderedWinners = seatOrderFromLeftOfButton.filter { winners.contains($0) }
                let fallbackWinners = orderedWinners.isEmpty ? winners.sorted() : orderedWinners
                for i in 0..<remainder {
                    let seat = fallbackWinners[i % fallbackWinners.count]
                    payouts[seat, default: 0] += 1
                }
            }

            awards.append(PotAward(potSlice: pot, winnerSeatIds: winners, payoutsBySeat: payouts))
        }

        return awards
    }
}
