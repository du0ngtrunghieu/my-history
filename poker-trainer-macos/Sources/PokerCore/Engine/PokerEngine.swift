import Foundation

/// Immutable snapshot of the poker table state passed safely to AI, Coach, and SwiftUI views.
public struct GameState: Codable, Sendable, Equatable {
    public var handNumber: Int
    public var tableSize: TableSize
    public var smallBlind: Int
    public var bigBlind: Int
    public var players: [Player]
    public var buttonSeatIndex: Int
    public var smallBlindSeatIndex: Int
    public var bigBlindSeatIndex: Int
    public var currentActorSeatIndex: Int?
    public var street: Street
    public var communityCards: [Card]
    public var committedPot: Int // Chips collected from finished streets
    public var currentStreetBet: Int
    public var lastFullRaiseSize: Int
    public var preflopAggressorSeat: Int?
    public var streetFirstAggressorSeat: Int?
    public var preflopRaiseCount: Int
    public var cbetOccurredThisHand: Bool
    public var actedSinceLastFullRaise: Set<Int>
    public var actionLog: [ActionEvent]
    public var winners: [HandWinnerSummary]
    public var handSummaryInsight: String
    public var isHandFinished: Bool
    public var isRunoutPending: Bool

    public var totalPot: Int {
        committedPot + players.reduce(0) { $0 + $1.currentStreetBet }
    }

    public var activeNonFoldedPlayers: [Player] {
        players.filter { !$0.isSittingOut && !$0.isFolded }
    }

    public var playersAbleToAct: [Player] {
        players.filter { $0.canActInBettingRound }
    }

    public var hero: Player? {
        players.first(where: \.isHero)
    }

    public var currentPots: [PotSlice] {
        var contribs: [Int: Int] = [:]
        var folded: Set<Int> = []
        for p in players {
            if p.totalHandContribution > 0 {
                contribs[p.seatIndex] = p.totalHandContribution
            }
            if p.isFolded || p.isSittingOut {
                folded.insert(p.seatIndex)
            }
        }
        return PotManager.buildPots(contributions: contribs, foldedSeats: folded)
    }

    public func player(at seatIndex: Int) -> Player? {
        players.first(where: { $0.seatIndex == seatIndex })
    }
}

public enum HandTransition: Sendable, Equatable {
    case nextActor(seatIndex: Int)
    case streetAdvanced(Street)
    case runoutRequired
    case handFinished(winners: [HandWinnerSummary])
}

/// Authoritative No-Limit Texas Hold'em state machine for 8/9/10-max cash training.
public final class PokerEngine: @unchecked Sendable {
    public private(set) var state: GameState
    private var deck: Deck
    private var seed: UInt64?

    // Per-hand tracking for accurate HUD stats
    private var vpipRecordedSeats: Set<Int> = []
    private var pfrRecordedSeats: Set<Int> = []
    private var threeBetOppSeats: Set<Int> = []
    private var cbetOppRecorded: Bool = false
    private var foldToCbetOppSeats: Set<Int> = []
    private var sawFlopRecorded: Bool = false

    public init(tableSize: TableSize = .nine, seed: UInt64? = nil) {
        self.seed = seed
        self.deck = Deck(shuffledWithSeed: seed)
        let players = Player.defaultRoster(tableSize: tableSize)
        self.state = GameState(
            handNumber: 0,
            tableSize: tableSize,
            smallBlind: PokerCurrency.smallBlind,
            bigBlind: PokerCurrency.bigBlind,
            players: players,
            buttonSeatIndex: 0,
            smallBlindSeatIndex: 1,
            bigBlindSeatIndex: 2,
            currentActorSeatIndex: nil,
            street: .preflop,
            communityCards: [],
            committedPot: 0,
            currentStreetBet: 0,
            lastFullRaiseSize: PokerCurrency.bigBlind,
            preflopAggressorSeat: nil,
            streetFirstAggressorSeat: nil,
            preflopRaiseCount: 0,
            cbetOccurredThisHand: false,
            actedSinceLastFullRaise: [],
            actionLog: [],
            winners: [],
            handSummaryInsight: "",
            isHandFinished: true,
            isRunoutPending: false
        )
    }

    public func resetTable(tableSize: TableSize, startingChips: Int = PokerCurrency.buyInChips) {
        self.state.tableSize = tableSize
        self.state.players = Player.defaultRoster(tableSize: tableSize, startingChips: startingChips)
        self.state.handNumber = 0
        self.state.buttonSeatIndex = 0
        self.state.isHandFinished = true
        self.state.isRunoutPending = false
        self.state.communityCards = []
        self.state.actionLog = []
        self.state.winners = []
    }

    public func rebuy(seatIndex: Int, amount: Int = PokerCurrency.buyInChips) {
        guard let idx = state.players.firstIndex(where: { $0.seatIndex == seatIndex }) else { return }
        state.players[idx].chips += amount
        state.players[idx].totalBuyInChips += amount
        state.players[idx].buyInCount += 1
        state.players[idx].isSittingOut = false
    }

    public func topUpToFullBuyIn(seatIndex: Int) {
        guard let idx = state.players.firstIndex(where: { $0.seatIndex == seatIndex }) else { return }
        let missing = max(0, PokerCurrency.buyInChips - state.players[idx].chips)
        guard missing > 0 else { return }
        state.players[idx].chips += missing
        state.players[idx].totalBuyInChips += missing
    }

    /// Starts a new hand, rotates the button, posts $5/$10 blinds, deals cards, and sets first actor.
    @discardableResult
    public func startNewHand(drillMode: DrillMode = .standardCash, autoRebuyBots: Bool = true) -> GameState {
        // Auto rebuy bots if configured
        if autoRebuyBots {
            for idx in state.players.indices where !state.players[idx].isHero {
                if state.players[idx].chips < PokerCurrency.bigBlind * 10 {
                    let topUp = PokerCurrency.buyInChips
                    state.players[idx].chips += topUp
                    state.players[idx].totalBuyInChips += topUp
                    state.players[idx].buyInCount += 1
                }
            }
        }

        // Apply short-stack drill adjustment if selected
        if drillMode == .shortStack {
            for idx in state.players.indices {
                if state.players[idx].chips > 350 || state.players[idx].chips < 150 {
                    let target = [200, 250, 300, 350].randomElement() ?? 250
                    let diff = target - state.players[idx].chips
                    state.players[idx].chips = target
                    state.players[idx].totalBuyInChips += diff
                }
            }
        }

        // Mark anyone with 0 chips as sitting out
        for idx in state.players.indices {
            state.players[idx].isSittingOut = state.players[idx].chips <= 0
            state.players[idx].holeCards = []
            state.players[idx].currentStreetBet = 0
            state.players[idx].totalHandContribution = 0
            state.players[idx].isFolded = state.players[idx].isSittingOut
            state.players[idx].isAllIn = false
            state.players[idx].lastAction = nil
            state.players[idx].revealedAtShowdown = false
        }

        let activeSeats = state.players.filter { !$0.isSittingOut }.map(\.seatIndex)
        guard activeSeats.count >= 2 else {
            state.isHandFinished = true
            state.currentActorSeatIndex = nil
            return state
        }

        state.handNumber += 1
        if let seed {
            deck = Deck(shuffledWithSeed: seed &+ UInt64(state.handNumber))
        } else {
            deck = Deck()
        }

        // Rotate dealer button clockwise among active seats
        if state.handNumber > 1 {
            state.buttonSeatIndex = nextSeat(after: state.buttonSeatIndex, from: activeSeats)
        } else if !activeSeats.contains(state.buttonSeatIndex) {
            state.buttonSeatIndex = activeSeats[0]
        }

        // Order seats clockwise starting at Button
        let orderedFromButton = seatsClockwise(startingAt: state.buttonSeatIndex, activeSeats: activeSeats)
        let positions = Position.positionsClockwiseFromButton(playerCount: orderedFromButton.count)

        for (offset, seatIdx) in orderedFromButton.enumerated() {
            if let pIdx = state.players.firstIndex(where: { $0.seatIndex == seatIdx }) {
                state.players[pIdx].position = positions[offset]
                state.players[pIdx].hud.handsPlayed += 1
            }
        }

        // Determine SB and BB seats
        if orderedFromButton.count == 2 {
            // Heads-up: Button is SB and acts first preflop
            state.smallBlindSeatIndex = orderedFromButton[0]
            state.bigBlindSeatIndex = orderedFromButton[1]
        } else {
            state.smallBlindSeatIndex = orderedFromButton[1]
            state.bigBlindSeatIndex = orderedFromButton[2]
        }

        // Reset hand state
        state.street = .preflop
        state.communityCards = []
        state.committedPot = 0
        state.currentStreetBet = 0
        state.lastFullRaiseSize = state.bigBlind
        state.preflopAggressorSeat = nil
        state.streetFirstAggressorSeat = nil
        state.preflopRaiseCount = 0
        state.cbetOccurredThisHand = false
        state.actedSinceLastFullRaise = []
        state.actionLog = []
        state.winners = []
        state.handSummaryInsight = ""
        state.isHandFinished = false
        state.isRunoutPending = false

        vpipRecordedSeats = []
        pfrRecordedSeats = []
        threeBetOppSeats = []
        cbetOppRecorded = false
        foldToCbetOppSeats = []
        sawFlopRecorded = false

        // Post Blinds
        postBlind(seatIndex: state.smallBlindSeatIndex, amount: state.smallBlind, isSmallBlind: true)
        postBlind(seatIndex: state.bigBlindSeatIndex, amount: state.bigBlind, isSmallBlind: false)
        state.currentStreetBet = max(
            state.player(at: state.smallBlindSeatIndex)?.currentStreetBet ?? 0,
            state.player(at: state.bigBlindSeatIndex)?.currentStreetBet ?? 0
        )
        // Ensure minimum full raise reference stays BB even if BB was short-stacked
        state.lastFullRaiseSize = state.bigBlind

        // Deal hole cards (with drill-mode curation for Hero when applicable)
        dealHoleCards(orderedSeats: orderedFromButton, drillMode: drillMode)

        // First preflop actor: UTG (left of BB), or SB/BTN in heads-up
        if orderedFromButton.count == 2 {
            state.currentActorSeatIndex = firstActionableSeat(startingFrom: state.smallBlindSeatIndex)
        } else {
            let utgSeat = nextSeat(after: state.bigBlindSeatIndex, from: activeSeats)
            state.currentActorSeatIndex = firstActionableSeat(startingFrom: utgSeat)
        }

        return state
    }

    private func dealHoleCards(orderedSeats: [Int], drillMode: DrillMode) {
        if drillMode != .standardCash && drillMode != .shortStack,
           let heroSeat = state.hero?.seatIndex {
            // Give Hero a realistic playable/borderline hand 75% of the time in Drill modes
            let roll = Double.random(in: 0..<1)
            if roll < 0.78 {
                let curated = pickCuratedHeroHand(for: drillMode)
                if curated.count == 2 {
                    deck.remove(cards: curated)
                    if let hIdx = state.players.firstIndex(where: { $0.seatIndex == heroSeat }) {
                        state.players[hIdx].holeCards = curated
                    }
                    for seat in orderedSeats where seat != heroSeat {
                        if let idx = state.players.firstIndex(where: { $0.seatIndex == seat }) {
                            state.players[idx].holeCards = deck.draw(2)
                        }
                    }
                    return
                }
            }
        }

        for seat in orderedSeats {
            if let idx = state.players.firstIndex(where: { $0.seatIndex == seat }) {
                state.players[idx].holeCards = deck.draw(2)
            }
        }
    }

    private func pickCuratedHeroHand(for drillMode: DrillMode) -> [Card] {
        let candidateHands: [String]
        switch drillMode {
        case .facing3Bet:
            candidateHands = ["AKs", "AQs", "AJs", "KQs", "QQ", "JJ", "TT", "99", "88", "AKo", "AQo", "KJs", "QJs", "JTs", "ATs"]
        case .cbetSpot:
            candidateHands = ["AKs", "AQs", "ATs", "KQs", "KJs", "QJs", "JTs", "T9s", "98s", "TT", "JJ", "QQ", "AQo", "KQo"]
        case .multiwayPot:
            candidateHands = ["A5s", "A4s", "KJs", "QJs", "JTs", "T9s", "98s", "87s", "76s", "77", "66", "55", "44", "33", "22"]
        case .preflopFullRing:
            candidateHands = ["AA", "KK", "QQ", "JJ", "TT", "99", "88", "77", "AKs", "AQs", "AJs", "ATs", "KQs", "KJs", "QJs", "JTs", "AKo", "AQo", "KQo", "A5s"]
        default:
            return []
        }

        let pick = candidateHands.randomElement() ?? "AKs"
        let ranks = Array(pick)
        guard ranks.count >= 2,
              let r1 = Rank.from(symbol: ranks[0]),
              let r2 = Rank.from(symbol: ranks[1]) else { return [] }

        let suits = Suit.allCases.shuffled()
        if r1 == r2 {
            return [Card(rank: r1, suit: suits[0]), Card(rank: r2, suit: suits[1])]
        } else if ranks.count == 3 && ranks[2] == "s" {
            return [Card(rank: r1, suit: suits[0]), Card(rank: r2, suit: suits[0])]
        } else {
            return [Card(rank: r1, suit: suits[0]), Card(rank: r2, suit: suits[1])]
        }
    }

    private func postBlind(seatIndex: Int, amount: Int, isSmallBlind: Bool) {
        guard let idx = state.players.firstIndex(where: { $0.seatIndex == seatIndex }) else { return }
        let actual = min(amount, state.players[idx].chips)
        state.players[idx].chips -= actual
        state.players[idx].currentStreetBet += actual
        state.players[idx].totalHandContribution += actual
        if state.players[idx].chips == 0 {
            state.players[idx].isAllIn = true
        }
        state.players[idx].lastAction = ActionDisplay(
            kind: isSmallBlind ? .smallBlind : .bigBlind,
            text: isSmallBlind ? "SB $\(actual)" : "BB $\(actual)",
            amount: actual
        )
        state.actionLog.append(
            ActionEvent(
                street: .preflop,
                seatIndex: seatIndex,
                playerName: state.players[idx].name,
                position: state.players[idx].position,
                isHero: state.players[idx].isHero,
                action: .bet(actual),
                displayText: isSmallBlind ? "Đặt SB $\(actual)" : "Đặt BB $\(actual)",
                amountAdded: actual,
                potAfter: state.totalPot
            )
        )
    }

    /// Computes exact legal actions for `seatIndex` under NLHE rules (including short all-in non-reopening).
    public func legalActions(for seatIndex: Int) -> LegalActions {
        guard let player = state.player(at: seatIndex),
              player.canActInBettingRound,
              state.currentActorSeatIndex == seatIndex,
              !state.isHandFinished else {
            return LegalActions(
                canFold: false, canCheck: false, callAmount: 0,
                canBet: false, canRaise: false,
                minBetOrRaiseTo: 0, maxBetOrRaiseTo: 0, canReopenBetting: false
            )
        }

        let toCall = max(0, state.currentStreetBet - player.currentStreetBet)
        let actualCall = min(toCall, player.chips)
        let maxTotalStreetBet = player.currentStreetBet + player.chips

        let canCheck = toCall == 0
        let canFold = toCall > 0

        // Short all-in rule: if player already acted since last full raise and currentBet was increased by < fullRaise,
        // they CANNOT raise or reopen betting.
        let hasActedSinceFullRaise = state.actedSinceLastFullRaise.contains(seatIndex)
        let canReopen = !hasActedSinceFullRaise || toCall >= state.lastFullRaiseSize

        if state.currentStreetBet == 0 {
            // Opening bet on flop/turn/river
            let minBet = min(state.bigBlind, maxTotalStreetBet)
            let canBet = player.chips > 0
            return LegalActions(
                canFold: false,
                canCheck: true,
                callAmount: 0,
                canBet: canBet,
                canRaise: false,
                minBetOrRaiseTo: minBet,
                maxBetOrRaiseTo: maxTotalStreetBet,
                canReopenBetting: true
            )
        } else {
            // Facing a bet or blind
            let minFullRaiseTo = state.currentStreetBet + max(state.bigBlind, state.lastFullRaiseSize)
            let hasChipsToRaise = maxTotalStreetBet > state.currentStreetBet
            let canRaise = canReopen && hasChipsToRaise
            let minRaiseTo = min(minFullRaiseTo, maxTotalStreetBet)

            return LegalActions(
                canFold: canFold,
                canCheck: canCheck,
                callAmount: actualCall,
                canBet: false,
                canRaise: canRaise,
                minBetOrRaiseTo: minRaiseTo,
                maxBetOrRaiseTo: maxTotalStreetBet,
                canReopenBetting: canReopen
            )
        }
    }

    /// Applies an action for `seatIndex`, updates HUD & pots, and advances actor/street/showdown.
    @discardableResult
    public func apply(
        action rawAction: PlayerAction,
        by seatIndex: Int,
        coachGrade: DecisionGrade? = nil
    ) -> HandTransition {
        guard let idx = state.players.firstIndex(where: { $0.seatIndex == seatIndex }),
              state.currentActorSeatIndex == seatIndex,
              !state.isHandFinished else {
            return .handFinished(winners: state.winners)
        }

        let legal = legalActions(for: seatIndex)
        let normalized = sanitizeAction(rawAction, legal: legal, player: state.players[idx])

        let prevStreetBet = state.currentStreetBet
        let playerPrevBet = state.players[idx].currentStreetBet
        let isAggressorStreetFirst = (state.streetFirstAggressorSeat == nil)

        // Track 3-bet opportunities preflop
        if state.street == .preflop && state.preflopRaiseCount == 1 && !threeBetOppSeats.contains(seatIndex) {
            state.players[idx].hud.threeBetOpps += 1
            threeBetOppSeats.insert(seatIndex)
        }

        // Track C-bet & Fold-to-C-bet opportunities on Flop
        if state.street == .flop {
            if !cbetOppRecorded && seatIndex == state.preflopAggressorSeat && prevStreetBet == 0 {
                state.players[idx].hud.cbetOpps += 1
                cbetOppRecorded = true
            }
            if state.cbetOccurredThisHand && seatIndex != state.preflopAggressorSeat && !foldToCbetOppSeats.contains(seatIndex) {
                state.players[idx].hud.foldToCbetOpps += 1
                foldToCbetOppSeats.insert(seatIndex)
            }
        }

        var addedChips = 0
        var displayText = ""
        var actionKind: ActionDisplay.Kind = .check

        switch normalized {
        case .fold:
            state.players[idx].isFolded = true
            actionKind = .fold
            displayText = "Fold"
            if state.street == .flop && state.cbetOccurredThisHand && seatIndex != state.preflopAggressorSeat {
                state.players[idx].hud.foldToCbetCount += 1
            }

        case .check:
            actionKind = .check
            displayText = "Check"
            state.actedSinceLastFullRaise.insert(seatIndex)

        case .call:
            addedChips = min(legal.callAmount, state.players[idx].chips)
            state.players[idx].chips -= addedChips
            state.players[idx].currentStreetBet += addedChips
            state.players[idx].totalHandContribution += addedChips
            if state.players[idx].chips == 0 {
                state.players[idx].isAllIn = true
                actionKind = .allIn
                displayText = "All-in $\(state.players[idx].currentStreetBet)"
            } else {
                actionKind = .call
                displayText = "Call $\(addedChips)"
            }
            state.actedSinceLastFullRaise.insert(seatIndex)
            recordVoluntaryPutInPot(seatIndex: seatIndex, isRaise: false)
            if state.street > .preflop {
                state.players[idx].hud.calls += 1
            }

        case .bet(let amount):
            let clampedTotal = min(max(amount, legal.minBetOrRaiseTo), legal.maxBetOrRaiseTo)
            addedChips = max(0, clampedTotal - playerPrevBet)
            state.players[idx].chips -= addedChips
            state.players[idx].currentStreetBet += addedChips
            state.players[idx].totalHandContribution += addedChips
            state.currentStreetBet = state.players[idx].currentStreetBet
            state.lastFullRaiseSize = max(state.bigBlind, state.currentStreetBet)
            state.actedSinceLastFullRaise = [seatIndex]

            if state.players[idx].chips == 0 {
                state.players[idx].isAllIn = true
                actionKind = .allIn
                displayText = "All-in $\(state.players[idx].currentStreetBet)"
            } else {
                actionKind = .bet
                displayText = "Bet $\(state.players[idx].currentStreetBet)"
            }
            if isAggressorStreetFirst {
                state.streetFirstAggressorSeat = seatIndex
            }
            if state.street == .flop && seatIndex == state.preflopAggressorSeat {
                state.cbetOccurredThisHand = true
                state.players[idx].hud.cbetCount += 1
            }
            if state.street > .preflop {
                state.players[idx].hud.betsAndRaises += 1
            }

        case .raise(let targetStreetBet):
            let clampedTotal = min(max(targetStreetBet, legal.minBetOrRaiseTo), legal.maxBetOrRaiseTo)
            addedChips = max(0, clampedTotal - playerPrevBet)
            let newStreetTotal = playerPrevBet + addedChips
            let raiseIncrement = newStreetTotal - prevStreetBet
            let isFullRaise = raiseIncrement >= state.lastFullRaiseSize

            state.players[idx].chips -= addedChips
            state.players[idx].currentStreetBet = newStreetTotal
            state.players[idx].totalHandContribution += addedChips

            if newStreetTotal > state.currentStreetBet {
                state.currentStreetBet = newStreetTotal
                if isFullRaise {
                    state.lastFullRaiseSize = raiseIncrement
                    state.actedSinceLastFullRaise = [seatIndex]
                } else {
                    // Short all-in: does NOT reopen betting for players who already acted
                    state.actedSinceLastFullRaise.insert(seatIndex)
                }
            } else {
                state.actedSinceLastFullRaise.insert(seatIndex)
            }

            if state.players[idx].chips == 0 {
                state.players[idx].isAllIn = true
                actionKind = .allIn
                displayText = "All-in $\(newStreetTotal)"
            } else {
                actionKind = .raise
                displayText = "Raise $\(newStreetTotal)"
            }

            if state.street == .preflop {
                state.preflopRaiseCount += 1
                state.preflopAggressorSeat = seatIndex
                if state.preflopRaiseCount == 2 {
                    state.players[idx].hud.threeBetCount += 1
                }
                recordVoluntaryPutInPot(seatIndex: seatIndex, isRaise: true)
            } else {
                if isAggressorStreetFirst {
                    state.streetFirstAggressorSeat = seatIndex
                }
                state.players[idx].hud.betsAndRaises += 1
            }

        case .allIn:
            // Normalize `.allIn` through raise/bet/call logic above
            addedChips = state.players[idx].chips
            let newTotal = playerPrevBet + addedChips
            let raiseIncrement = newTotal - prevStreetBet
            let isFullRaise = raiseIncrement >= state.lastFullRaiseSize

            state.players[idx].chips = 0
            state.players[idx].currentStreetBet = newTotal
            state.players[idx].totalHandContribution += addedChips
            state.players[idx].isAllIn = true

            if newTotal > prevStreetBet {
                state.currentStreetBet = newTotal
                if isFullRaise {
                    state.lastFullRaiseSize = max(state.bigBlind, raiseIncrement)
                    state.actedSinceLastFullRaise = [seatIndex]
                } else {
                    state.actedSinceLastFullRaise.insert(seatIndex)
                }
                if state.street == .preflop {
                    state.preflopRaiseCount += 1
                    state.preflopAggressorSeat = seatIndex
                    if state.preflopRaiseCount == 2 {
                        state.players[idx].hud.threeBetCount += 1
                    }
                    recordVoluntaryPutInPot(seatIndex: seatIndex, isRaise: true)
                } else {
                    state.players[idx].hud.betsAndRaises += 1
                }
            } else {
                state.actedSinceLastFullRaise.insert(seatIndex)
                recordVoluntaryPutInPot(seatIndex: seatIndex, isRaise: false)
                if state.street > .preflop {
                    state.players[idx].hud.calls += 1
                }
            }
            actionKind = .allIn
            displayText = "All-in $\(newTotal)"
        }

        state.players[idx].lastAction = ActionDisplay(kind: actionKind, text: displayText, amount: addedChips)
        state.actionLog.append(
            ActionEvent(
                street: state.street,
                seatIndex: seatIndex,
                playerName: state.players[idx].name,
                position: state.players[idx].position,
                isHero: state.players[idx].isHero,
                action: normalized,
                displayText: displayText,
                amountAdded: addedChips,
                potAfter: state.totalPot,
                coachGrade: coachGrade
            )
        )

        // Check if only 1 active non-folded player remains -> immediate win
        let remaining = state.activeNonFoldedPlayers
        if remaining.count == 1, let soleWinner = remaining.first {
            return finishByFold(winnerSeatIndex: soleWinner.seatIndex)
        }

        // Check if betting round is complete
        if isBettingRoundComplete() {
            return advanceStreetOrFinish()
        }

        // Find next actionable seat clockwise
        let nextSeatIdx = findNextActionableSeat(after: seatIndex)
        state.currentActorSeatIndex = nextSeatIdx
        if let nextSeatIdx {
            return .nextActor(seatIndex: nextSeatIdx)
        } else {
            return advanceStreetOrFinish()
        }
    }

    /// Deals one runout street (or finishes showdown) when `isRunoutPending == true`.
    /// Used by UI for clean Flop -> Turn -> River reveal animations, or called in a loop in headless mode.
    @discardableResult
    public func stepRunoutStreet() -> HandTransition {
        guard !state.isHandFinished else {
            return .handFinished(winners: state.winners)
        }
        switch state.street {
        case .preflop:
            state.street = .flop
            state.communityCards.append(contentsOf: deck.draw(3))
            recordSawFlop()
            return .streetAdvanced(.flop)
        case .flop:
            state.street = .turn
            state.communityCards.append(contentsOf: deck.draw(1))
            return .streetAdvanced(.turn)
        case .turn:
            state.street = .river
            state.communityCards.append(contentsOf: deck.draw(1))
            return .streetAdvanced(.river)
        case .river, .showdown:
            return finishAtShowdown()
        }
    }

    /// Completes all remaining community streets immediately and settles showdown (useful for headless tests).
    @discardableResult
    public func runoutImmediatelyAndFinish() -> [HandWinnerSummary] {
        while !state.isHandFinished {
            _ = stepRunoutStreet()
        }
        return state.winners
    }

    private func sanitizeAction(_ raw: PlayerAction, legal: LegalActions, player: Player) -> PlayerAction {
        switch raw {
        case .fold:
            if legal.canFold { return .fold }
            return legal.canCheck ? .check : .call
        case .check:
            if legal.canCheck { return .check }
            return .call
        case .call:
            if legal.canCheck && legal.callAmount == 0 { return .check }
            return .call
        case .bet(let amt):
            if legal.canBet {
                let clamped = min(max(amt, legal.minBetOrRaiseTo), legal.maxBetOrRaiseTo)
                return .bet(clamped)
            } else if legal.canRaise {
                let clamped = min(max(amt, legal.minBetOrRaiseTo), legal.maxBetOrRaiseTo)
                return .raise(to: clamped)
            }
            return legal.canCheck ? .check : .call
        case .raise(let total):
            if legal.canRaise {
                let clamped = min(max(total, legal.minBetOrRaiseTo), legal.maxBetOrRaiseTo)
                return .raise(to: clamped)
            } else if legal.canBet {
                let clamped = min(max(total, legal.minBetOrRaiseTo), legal.maxBetOrRaiseTo)
                return .bet(clamped)
            }
            return legal.canCheck ? .check : .call
        case .allIn:
            if legal.maxBetOrRaiseTo > state.currentStreetBet {
                if legal.canBet {
                    return .bet(legal.maxBetOrRaiseTo)
                } else if legal.canRaise {
                    return .raise(to: legal.maxBetOrRaiseTo)
                }
            }
            return legal.canCheck ? .check : .call
        }
    }

    private func recordVoluntaryPutInPot(seatIndex: Int, isRaise: Bool) {
        guard state.street == .preflop else { return }
        guard let idx = state.players.firstIndex(where: { $0.seatIndex == seatIndex }) else { return }
        if !vpipRecordedSeats.contains(seatIndex) {
            state.players[idx].hud.vpipHands += 1
            vpipRecordedSeats.insert(seatIndex)
        }
        if isRaise && !pfrRecordedSeats.contains(seatIndex) {
            state.players[idx].hud.pfrHands += 1
            pfrRecordedSeats.insert(seatIndex)
        }
    }

    private func recordSawFlop() {
        guard !sawFlopRecorded else { return }
        sawFlopRecorded = true
        for idx in state.players.indices where state.players[idx].isActiveInHand {
            state.players[idx].hud.sawFlop += 1
        }
    }

    private func isBettingRoundComplete() -> Bool {
        let actionable = state.playersAbleToAct
        if actionable.isEmpty { return true }

        for p in actionable {
            if p.currentStreetBet != state.currentStreetBet {
                return false
            }
            if !state.actedSinceLastFullRaise.contains(p.seatIndex) {
                return false
            }
        }
        return true
    }

    private func collectStreetBetsIntoPot() {
        var streetTotal = 0
        for idx in state.players.indices {
            streetTotal += state.players[idx].currentStreetBet
            state.players[idx].currentStreetBet = 0
            if !state.players[idx].isFolded && !state.players[idx].isAllIn {
                state.players[idx].lastAction = nil
            }
        }
        state.committedPot += streetTotal
        state.currentStreetBet = 0
        state.lastFullRaiseSize = state.bigBlind
        state.actedSinceLastFullRaise = []
        state.streetFirstAggressorSeat = nil
    }

    private func advanceStreetOrFinish() -> HandTransition {
        collectStreetBetsIntoPot()

        // If 1 or fewer players have chips left to bet, skip betting and enter runout
        let canBetCount = state.playersAbleToAct.count
        if canBetCount <= 1 {
            if state.street == .river {
                return finishAtShowdown()
            }
            state.currentActorSeatIndex = nil
            state.isRunoutPending = true
            return .runoutRequired
        }

        switch state.street {
        case .preflop:
            state.street = .flop
            state.communityCards.append(contentsOf: deck.draw(3))
            recordSawFlop()
        case .flop:
            state.street = .turn
            state.communityCards.append(contentsOf: deck.draw(1))
        case .turn:
            state.street = .river
            state.communityCards.append(contentsOf: deck.draw(1))
        case .river, .showdown:
            return finishAtShowdown()
        }

        let firstPostflop = findFirstPostflopActor()
        state.currentActorSeatIndex = firstPostflop
        if firstPostflop == nil {
            state.isRunoutPending = true
            return .runoutRequired
        }
        return .streetAdvanced(state.street)
    }

    private func finishByFold(winnerSeatIndex: Int) -> HandTransition {
        collectStreetBetsIntoPot()
        let total = state.committedPot
        state.committedPot = 0
        state.currentActorSeatIndex = nil
        state.isRunoutPending = false
        state.isHandFinished = true

        var winnerSummary: [HandWinnerSummary] = []
        if let idx = state.players.firstIndex(where: { $0.seatIndex == winnerSeatIndex }) {
            state.players[idx].chips += total
            let summary = HandWinnerSummary(
                seatIndex: winnerSeatIndex,
                playerName: state.players[idx].name,
                position: state.players[idx].position,
                amountWonChips: total,
                handDescription: "Tất cả đối thủ đã Fold",
                holeCards: state.players[idx].holeCards
            )
            winnerSummary = [summary]
            state.handSummaryInsight = "\(state.players[idx].name) thắng pot \(PokerCurrency.formatDual(total)) vì đối thủ bỏ bài."
        }
        state.winners = winnerSummary
        return .handFinished(winners: winnerSummary)
    }

    private func finishAtShowdown() -> HandTransition {
        collectStreetBetsIntoPot()
        state.street = .showdown
        state.currentActorSeatIndex = nil
        state.isRunoutPending = false
        state.isHandFinished = true

        let contenders = state.activeNonFoldedPlayers
        var contribs: [Int: Int] = [:]
        var folded: Set<Int> = []
        for p in state.players {
            if p.totalHandContribution > 0 {
                contribs[p.seatIndex] = p.totalHandContribution
            }
            if p.isFolded || p.isSittingOut {
                folded.insert(p.seatIndex)
            }
        }
        let pots = PotManager.buildPots(contributions: contribs, foldedSeats: folded)

        var scores: [Int: UInt32] = [:]
        var descriptions: [Int: String] = [:]
        for idx in state.players.indices where state.players[idx].isActiveInHand {
            let p = state.players[idx]
            state.players[idx].revealedAtShowdown = true
            state.players[idx].hud.wentToShowdown += 1
            let eval = HandEvaluator.evaluate(p.holeCards + state.communityCards)
            scores[p.seatIndex] = eval.score
            descriptions[p.seatIndex] = eval.vietnameseDescription
        }

        let orderedLeftOfButton = seatsClockwiseLeftOfButton()
        let awards = PotManager.resolveShowdown(
            pots: pots,
            handScores: scores,
            seatOrderFromLeftOfButton: orderedLeftOfButton
        )

        var totalWonBySeat: [Int: Int] = [:]
        for award in awards {
            for (seat, amt) in award.payoutsBySeat {
                totalWonBySeat[seat, default: 0] += amt
            }
        }

        var summaries: [HandWinnerSummary] = []
        for (seat, amount) in totalWonBySeat.sorted(by: { $0.value > $1.value }) {
            if let idx = state.players.firstIndex(where: { $0.seatIndex == seat }) {
                state.players[idx].chips += amount
                state.players[idx].hud.wonAtShowdown += 1
                summaries.append(
                    HandWinnerSummary(
                        seatIndex: seat,
                        playerName: state.players[idx].name,
                        position: state.players[idx].position,
                        amountWonChips: amount,
                        handDescription: descriptions[seat] ?? "Bài mạnh nhất",
                        holeCards: state.players[idx].holeCards
                    )
                )
            }
        }

        state.committedPot = 0
        state.winners = summaries
        if let top = summaries.first {
            state.handSummaryInsight = "\(top.playerName) (\(top.position.shortName)) thắng \(PokerCurrency.formatDual(top.amountWonChips)) với \(top.handDescription)."
        }
        let _ = contenders
        return .handFinished(winners: summaries)
    }

    private func seatsClockwise(startingAt startSeat: Int, activeSeats: [Int]) -> [Int] {
        let sorted = activeSeats.sorted()
        guard let startIdx = sorted.firstIndex(of: startSeat) else { return sorted }
        return Array(sorted[startIdx...]) + Array(sorted[..<startIdx])
    }

    private func seatsClockwiseLeftOfButton() -> [Int] {
        let allSeats = state.players.map(\.seatIndex).sorted()
        let orderedFromBtn = seatsClockwise(startingAt: state.buttonSeatIndex, activeSeats: allSeats)
        guard orderedFromBtn.count > 1 else { return orderedFromBtn }
        return Array(orderedFromBtn.dropFirst()) + [orderedFromBtn[0]]
    }

    private func nextSeat(after seat: Int, from seatList: [Int]) -> Int {
        let sorted = seatList.sorted()
        guard !sorted.isEmpty else { return seat }
        for candidate in sorted where candidate > seat {
            return candidate
        }
        return sorted[0]
    }

    private func firstActionableSeat(startingFrom seat: Int) -> Int? {
        let allSeats = state.players.map(\.seatIndex).sorted()
        let ordered = seatsClockwise(startingAt: seat, activeSeats: allSeats)
        for s in ordered {
            if let p = state.player(at: s), p.canActInBettingRound {
                return s
            }
        }
        return nil
    }

    private func findNextActionableSeat(after seat: Int) -> Int? {
        let allSeats = state.players.map(\.seatIndex).sorted()
        let ordered = seatsClockwise(startingAt: seat, activeSeats: allSeats)
        for s in ordered.dropFirst() {
            if let p = state.player(at: s), p.canActInBettingRound {
                return s
            }
        }
        return nil
    }

    private func findFirstPostflopActor() -> Int? {
        let allSeats = state.players.map(\.seatIndex).sorted()
        let ordered = seatsClockwise(startingAt: state.buttonSeatIndex, activeSeats: allSeats)
        for s in ordered.dropFirst() {
            if let p = state.player(at: s), p.canActInBettingRound {
                return s
            }
        }
        if let btn = state.player(at: state.buttonSeatIndex), btn.canActInBettingRound {
            return state.buttonSeatIndex
        }
        return nil
    }
}
