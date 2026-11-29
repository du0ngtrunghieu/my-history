import Testing
@testable import PokerCore

@Suite("PokerEngine & Full-Ring Simulation Tests")
struct PokerEngineTests {
    @Test("Initializes 8, 9, and 10 player tables with $5/$10 blinds and 1,000 chip buy-ins")
    func tableSizesAndBlinds() {
        for size in TableSize.allCases {
            let engine = PokerEngine(tableSize: size, seed: 42)
            let state = engine.startNewHand(drillMode: .standardCash, autoRebuyBots: false)

            #expect(state.players.count == size.rawValue)
            #expect(state.smallBlind == 5)
            #expect(state.bigBlind == 10)
            #expect(state.totalPot == 15)

            let totalChips = state.players.reduce(0) { $0 + $1.chips } + state.totalPot
            #expect(totalChips == size.rawValue * 1000)

            let positions = state.players.map(\.position)
            #expect(positions.contains(.btn))
            #expect(positions.contains(.sb))
            #expect(positions.contains(.bb))
            #expect(positions.contains(.utg))
            if size == .ten {
                #expect(positions.contains(.mp))
            }
        }
    }

    @Test("Short all-in does not reopen betting for a player who already acted")
    func shortAllInDoesNotReopen() {
        let engine = PokerEngine(tableSize: .nine, seed: 99)
        engine.resetTable(tableSize: .nine, startingChips: 1000)
        // Give seat 4 (UTG+1) a short stack of 40 chips so raising from 30 -> 40 (+10 < lastFullRaiseSize 20) is a short all-in
        engine.rebuy(seatIndex: 4, amount: -960)
        _ = engine.startNewHand(drillMode: .standardCash, autoRebuyBots: false)

        // Seat 3 (UTG) raises to $30 (increment +$20)
        _ = engine.apply(action: .raise(to: 30), by: 3)
        // Seat 4 (UTG+1) goes all-in for $40 (increment +$10 < 20 -> short all-in!)
        _ = engine.apply(action: .allIn, by: 4)
        // Seats 5,6,7,8,0,1,2 fold
        for s in [5, 6, 7, 8, 0, 1, 2] {
            _ = engine.apply(action: .fold, by: s)
        }
        // Now back to seat 3 (UTG) who already acted since last full raise:
        // Seat 3 can Call $10 or Fold, CANNOT Raise!
        let legal = engine.legalActions(for: 3)
        #expect(legal.callAmount == 10)
        #expect(legal.canFold == true)
        #expect(legal.canReopenBetting == false)
        #expect(legal.canRaise == false)
    }

    @Test("200-hand full-ring simulation stress test across 8, 9, and 10 max conserves exact chip totals")
    func fullRingSimulationChipConservation() {
        for size in TableSize.allCases {
            let engine = PokerEngine(tableSize: size, seed: UInt64(size.rawValue * 1000))
            var rangeModel = OpponentRangeModel()

            let handsPerTable = 70
            for handIdx in 1...handsPerTable {
                let startingTotal = engine.state.players.reduce(0) { $0 + $1.chips }
                let state = engine.startNewHand(drillMode: .standardCash, autoRebuyBots: true)
                let afterRebuyTotal = state.players.reduce(0) { $0 + $1.chips } + state.totalPot
                #expect(afterRebuyTotal >= startingTotal)

                rangeModel.resetForNewHand(players: state.players)

                var safetyCounter = 0
                while !engine.state.isHandFinished && safetyCounter < 400 {
                    safetyCounter += 1
                    if engine.state.isRunoutPending {
                        _ = engine.runoutImmediatelyAndFinish()
                        break
                    }
                    guard let actor = engine.state.currentActorSeatIndex else {
                        _ = engine.runoutImmediatelyAndFinish()
                        break
                    }
                    let player = engine.state.player(at: actor)!
                    let decision = BotAI.decideAction(
                        state: engine.state,
                        seatIndex: actor,
                        rangeModel: rangeModel,
                        equityIterations: 120,
                        seed: UInt64(handIdx * 1000 + safetyCounter)
                    )
                    rangeModel.updateAfterAction(
                        seatIndex: actor,
                        action: decision.action,
                        street: engine.state.street,
                        position: player.position,
                        archetype: player.archetype,
                        preflopRaiseCountBefore: engine.state.preflopRaiseCount,
                        board: engine.state.communityCards
                    )
                    let transition = engine.apply(action: decision.action, by: actor)
                    if case .runoutRequired = transition {
                        _ = engine.runoutImmediatelyAndFinish()
                    }
                }

                #expect(engine.state.isHandFinished)
                let endTotal = engine.state.players.reduce(0) { $0 + $1.chips }
                #expect(endTotal == afterRebuyTotal)
            }
        }
    }
}
