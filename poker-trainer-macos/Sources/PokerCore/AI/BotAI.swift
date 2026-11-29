import Foundation

public struct BotDecision: Sendable, Equatable {
    public let action: PlayerAction
    public let rationale: String
}

/// Intelligent Full-Ring NLHE Bot Engine combining preflop GTO/exploitative ranges,
/// range-weighted Monte Carlo equity, SPR/MDF/pot odds, blockers, and HUD adaptation.
public enum BotAI {
    public static func decideAction(
        state: GameState,
        seatIndex: Int,
        rangeModel: OpponentRangeModel,
        equityIterations: Int = 550,
        seed: UInt64? = nil
    ) -> BotDecision {
        guard let bot = state.player(at: seatIndex),
              bot.holeCards.count == 2 else {
            return BotDecision(action: .check, rationale: "No cards")
        }

        let engineSnapshot = buildLegalActions(state: state, player: bot)
        var rng = SeededRNG(seed: seed ?? UInt64.random(in: 1...UInt64.max))

        let decision: BotDecision
        if state.street == .preflop {
            decision = decidePreflop(state: state, bot: bot, legal: engineSnapshot, rng: &rng)
        } else {
            decision = decidePostflop(
                state: state,
                bot: bot,
                legal: engineSnapshot,
                rangeModel: rangeModel,
                iterations: equityIterations,
                rng: &rng
            )
        }

        return BotDecision(
            action: sanitize(decision.action, legal: engineSnapshot, currentStreetBet: state.currentStreetBet),
            rationale: decision.rationale
        )
    }

    // MARK: - Preflop

    private static func decidePreflop(
        state: GameState,
        bot: Player,
        legal: LegalActions,
        rng: inout SeededRNG
    ) -> BotDecision {
        let archetype = bot.archetype ?? .tag
        let profile = archetype.profile
        let hand = CanonicalHand(cards: bot.holeCards)
        let bb = Double(state.bigBlind)
        let effStackBB = Double(bot.chips + bot.currentStreetBet) / bb

        let hero = state.hero
        let heroVPIP = hero?.hud.vpip ?? 22.0
        let heroHands = hero?.hud.handsPlayed ?? 0
        let heroAdaptation = (heroHands >= 10) ? profile.heroAdaptationWeight : 0.0

        // Detect limpers vs raisers
        let limpers = state.players.filter {
            !$0.isSittingOut && !$0.isFolded && $0.seatIndex != bot.seatIndex && $0.currentStreetBet == state.bigBlind && state.preflopRaiseCount == 0
        }.count
        let callers = max(0, state.players.filter {
            !$0.isSittingOut && !$0.isFolded && $0.seatIndex != bot.seatIndex && $0.seatIndex != state.preflopAggressorSeat && $0.currentStreetBet > state.bigBlind
        }.count)

        let roll = nextUnit(&rng)
        let effectiveScore = hand.powerScore + (profile.openLooseness - 1.0) * 13.0

        // 1. Unraised pot (RFI or facing limps)
        if state.preflopRaiseCount == 0 {
            let threshold = PreflopRanges.rfiScoreThreshold(position: bot.position, tableSize: state.tableSize)
            let adjustedScore = effectiveScore + (limpers > 0 ? -Double(limpers) * 1.5 : 0)

            // Short stack jam (< 15 BB)
            if effStackBB <= 15.0 && adjustedScore >= threshold - 3.0 {
                return BotDecision(action: .allIn, rationale: "Short-stack jam \(hand.code)")
            }

            // Limp tendency (Calling Station / Tricky slowplay)
            if limpers == 0 && roll < profile.limpTendency && hand.powerScore >= 46.0 && hand.powerScore < 84.0 {
                if legal.canCheck {
                    return BotDecision(action: .check, rationale: "Check BB")
                }
                return BotDecision(action: .call, rationale: "\(archetype.shortTag) limp \(hand.code)")
            }

            if limpers == 0 {
                if adjustedScore >= threshold {
                    let openChips = openRaiseChips(position: bot.position, state: state, archetype: archetype)
                    if openChips >= bot.chips + bot.currentStreetBet {
                        return BotDecision(action: .allIn, rationale: "Open shove")
                    }
                    return BotDecision(action: .raise(to: openChips), rationale: "Open raise \(hand.code) from \(bot.position.shortName)")
                } else if legal.canCheck {
                    return BotDecision(action: .check, rationale: "Check option in BB")
                } else if bot.position == .sb && hand.powerScore >= 45.0 && profile.callDownLooseness >= 1.0 {
                    return BotDecision(action: .call, rationale: "Complete SB cheaply")
                }
                return BotDecision(action: .fold, rationale: "Fold \(hand.code) in \(bot.position.shortName)")
            } else {
                // Facing limpers
                let isoThreshold = threshold + Double(min(limpers, 3)) * 2.5
                if adjustedScore >= isoThreshold {
                    let isoTotal = Int((3.0 + Double(limpers)) * bb)
                    return BotDecision(action: .raise(to: isoTotal), rationale: "Iso-raise limpers with \(hand.code)")
                }
                let isSpeculative = hand.isPair || (hand.suited && (hand.highRank == .ace || (hand.highRank.rawValue - hand.lowRank.rawValue) <= 2))
                if legal.canCheck {
                    return BotDecision(action: .check, rationale: "BB check vs limpers")
                }
                if isSpeculative || (profile.callDownLooseness >= 1.2 && hand.powerScore >= 42.0) {
                    return BotDecision(action: .call, rationale: "Over-limp speculative \(hand.code)")
                }
                return BotDecision(action: .fold, rationale: "Fold vs limpers")
            }
        }

        // 2. Facing 1 open-raise
        if state.preflopRaiseCount == 1 {
            let openerPos = state.preflopAggressorSeat.flatMap { state.player(at: $0)?.position } ?? .mp
            let openBB = Double(state.currentStreetBet) / bb
            let gto = PreflopRanges.evaluateVsOpen(
                hand: hand,
                heroPosition: bot.position,
                openerPosition: openerPos,
                numCallers: callers,
                openSizeBB: openBB,
                effectiveStackBB: effStackBB
            )

            // Adapt 3-betting against loose Hero
            let openerIsHero = (state.preflopAggressorSeat == hero?.seatIndex)
            let extra3BetVsLooseHero = (openerIsHero && heroVPIP > 34.0) ? heroAdaptation * 6.0 : 0.0
            let threeBetScore = hand.powerScore + (profile.threeBetBias - 1.0) * 10.0 + extra3BetVsLooseHero

            if threeBetScore >= 82.0 || (gto.primary != .fold && roll < 0.35 * profile.threeBetBias && threeBetScore >= 73.0) {
                let mult = Position.isInPosition(hero: bot.position, vs: openerPos) ? 3.0 : 3.7
                let threeBetTotal = roundTo5(Int(Double(state.currentStreetBet) * mult))
                if threeBetTotal >= bot.chips + bot.currentStreetBet || effStackBB <= 22.0 {
                    return BotDecision(action: .allIn, rationale: "3-Bet shove \(hand.code)")
                }
                return BotDecision(action: .raise(to: threeBetTotal), rationale: "3-Bet \(hand.code) vs \(openerPos.shortName)")
            }

            // Calling Station calls much wider preflop
            let callAdjust = (profile.callDownLooseness - 1.0) * 14.0
            if gto.primary == .call || (hand.powerScore + callAdjust >= 60.0 && Double(legal.callAmount) <= Double(bot.chips) * 0.14) {
                return BotDecision(action: .call, rationale: "Call open with \(hand.code)")
            }

            // Light 3-bet bluff by Shark/LAG
            if (archetype == .gtoShark || archetype == .lag) && hand.highRank == .ace && hand.suited && hand.lowRank <= .five && roll < 0.45 {
                let threeBetTotal = roundTo5(Int(Double(state.currentStreetBet) * 3.2))
                return BotDecision(action: .raise(to: threeBetTotal), rationale: "Polarized 3-bet bluff \(hand.code)")
            }

            return BotDecision(action: .fold, rationale: "Fold vs open")
        }

        // 3. Facing 3-bet / 4-bet+
        let raiseCount = state.preflopRaiseCount
        if raiseCount == 2 {
            if hand.powerScore >= 92.0 || (archetype == .lag && hand.powerScore >= 88.0 && roll < 0.5) {
                let fourBetTotal = roundTo5(Int(Double(state.currentStreetBet) * 2.4))
                if effStackBB <= 45.0 || fourBetTotal >= bot.chips + bot.currentStreetBet {
                    return BotDecision(action: .allIn, rationale: "4-Bet All-in \(hand.code)")
                }
                return BotDecision(action: .raise(to: fourBetTotal), rationale: "4-Bet \(hand.code)")
            }
            if hand.powerScore >= (75.0 - (profile.callDownLooseness - 1.0) * 10.0) && Double(legal.callAmount) <= Double(bot.chips) * 0.25 {
                return BotDecision(action: .call, rationale: "Call 3-bet \(hand.code)")
            }
            return BotDecision(action: .fold, rationale: "Fold vs 3-bet")
        } else {
            // Facing 4-bet+
            if hand.powerScore >= 95.0 { // AA, KK, AKs
                return BotDecision(action: .allIn, rationale: "5-Bet Jam \(hand.code)")
            }
            if hand.powerScore >= 90.0 && Double(legal.callAmount) <= Double(bot.chips) * 0.35 {
                return BotDecision(action: .call, rationale: "Call 4-bet \(hand.code)")
            }
            return BotDecision(action: .fold, rationale: "Fold vs 4-bet")
        }
    }

    // MARK: - Postflop

    private static func decidePostflop(
        state: GameState,
        bot: Player,
        legal: LegalActions,
        rangeModel: OpponentRangeModel,
        iterations: Int,
        rng: inout SeededRNG
    ) -> BotDecision {
        let archetype = bot.archetype ?? .tag
        let profile = archetype.profile
        let situation = BoardAnalyzer.analyze(holeCards: bot.holeCards, board: state.communityCards)
        let activeOpponents = state.activeNonFoldedPlayers.filter { $0.seatIndex != bot.seatIndex }
        let oppCount = max(1, activeOpponents.count)
        let isMultiway = oppCount >= 2

        // Build dead cards & opponent weighted ranges
        let deadCards: Set<UInt8> = Set(bot.holeCards.map(\.id) + state.communityCards.map(\.id))
        let oppRanges: [[WeightedCombo]] = activeOpponents.map { opp in
            rangeModel.weightedCombos(for: opp.seatIndex, deadCards: deadCards)
        }

        let equityResult = EquityEngine.estimateEquity(
            heroCards: bot.holeCards,
            board: state.communityCards,
            opponentCount: oppCount,
            opponentWeightedRanges: oppRanges,
            iterations: iterations,
            seed: rng.next()
        )
        let equity = equityResult.equity
        let pot = max(1, state.totalPot)
        let effectiveStack = min(bot.chips, activeOpponents.map(\.chips).max() ?? bot.chips)
        let spr = Double(effectiveStack) / Double(pot)
        let roll = nextUnit(&rng)

        let hero = state.hero
        let heroHands = hero?.hud.handsPlayed ?? 0
        let heroIsStation = heroHands >= 10 && (hero?.hud.wtsdPct ?? 30) > 38 && (hero?.hud.aggressionFactor ?? 2.0) < 1.8
        let heroIsManiac = heroHands >= 10 && (hero?.hud.aggressionFactor ?? 2.0) > 4.0

        // Case A: Facing a bet (toCall > 0)
        if legal.callAmount > 0 {
            let toCall = Double(legal.callAmount)
            let potOdds = toCall / (Double(pot) + toCall)
            let impliedBonus = (state.street < .river && situation.draws.estimatedOuts >= 8 && spr >= 2.5) ? 0.08 : 0.0
            let effectiveEquity = min(0.99, equity + impliedBonus)

            // Slowplay trap for Tricky/Shark on dry boards
            let isMonster = situation.madeDetail >= .set
            let isStrongValue = situation.madeDetail >= .twoPair || (situation.madeDetail >= .topPairGoodKicker && equity >= 0.70)
            let isStrongDraw = situation.draws.isComboDraw || situation.draws.hasNutFlushDraw || (situation.draws.hasOESD && state.street == .flop)

            if isMonster {
                if situation.texture.wetness < 0.35 && roll < profile.slowplayProbability && state.street < .river {
                    return BotDecision(action: .call, rationale: "Slowplay monster on dry board")
                }
                if legal.canRaise {
                    let raiseTarget = raiseSizing(state: state, bot: bot, legal: legal, fractionOfPot: 0.80)
                    return BotDecision(action: .raise(to: raiseTarget), rationale: "Raise value with \(situation.madeDetail.vietnameseName)")
                }
                return BotDecision(action: .call, rationale: "Call monster")
            }

            if isStrongValue && equity >= 0.72 && legal.canRaise && (!isMultiway || situation.madeDetail >= .twoPair) {
                if roll < (0.55 + profile.bluffFrequency * 0.3) {
                    let raiseTarget = raiseSizing(state: state, bot: bot, legal: legal, fractionOfPot: 0.75)
                    return BotDecision(action: .raise(to: raiseTarget), rationale: "Value raise \(situation.madeDetail.vietnameseName)")
                }
            }

            // Semi-bluff raise with strong draws (Shark/LAG/Tricky, avoid against Calling Stations)
            if isStrongDraw && state.street < .river && legal.canRaise && !isMultiway {
                let semiBluffChance = profile.bluffFrequency * (heroIsStation ? 0.25 : 0.90)
                if roll < semiBluffChance && spr >= 1.5 {
                    let raiseTarget = raiseSizing(state: state, bot: bot, legal: legal, fractionOfPot: 0.75)
                    return BotDecision(action: .raise(to: raiseTarget), rationale: "Semi-bluff raise with draw")
                }
            }

            // Call down decision adjusted by archetype & hero AF
            var requiredEq = potOdds / max(0.60, profile.callDownLooseness * 0.92)
            if heroIsManiac && profile.heroAdaptationWeight > 0.4 {
                requiredEq *= 0.80 // Call down maniac Hero lighter
            }
            // Nit respects big river raises
            if archetype == .nit && state.street == .river && toCall >= Double(pot) * 0.65 && situation.madeDetail < .twoPair {
                requiredEq += 0.14
            }

            if effectiveEquity >= requiredEq {
                return BotDecision(action: .call, rationale: "Call with \(Int((equity * 100).rounded()))% eq vs \(Int((potOdds * 100).rounded()))% odds")
            }

            return BotDecision(action: .fold, rationale: "Fold: equity \(Int((equity * 100).rounded()))% < pot odds \(Int((potOdds * 100).rounded()))%")
        }

        // Case B: Checked to bot (canCheck == true)
        let isPreflopAggressor = (state.preflopAggressorSeat == bot.seatIndex)
        let isInPosition = activeOpponents.allSatisfy { Position.isInPosition(hero: bot.position, vs: $0.position) }
        let strongHand = situation.madeDetail >= .twoPair || (situation.madeDetail >= .topPairGoodKicker && equity >= 0.65)
        let mediumShowdown = situation.madeDetail >= .middlePair && equity >= 0.46

        // Slowplay trap on flop occasionally
        if situation.madeDetail >= .set && state.street == .flop && situation.texture.wetness < 0.30 && roll < profile.slowplayProbability {
            return BotDecision(action: .check, rationale: "Trap check monster on dry flop")
        }

        // Value bet
        if strongHand || (mediumShowdown && !isMultiway && archetype != .callingStation && equity >= 0.56) {
            let fraction: Double
            if situation.texture.wetness >= 0.60 || isMultiway {
                fraction = 0.68
            } else if state.street == .river && heroIsStation {
                fraction = 0.85 // Bet bigger for value vs Calling Station
            } else if state.street == .flop && isPreflopAggressor && situation.texture.wetness <= 0.35 {
                fraction = 0.35
            } else {
                fraction = 0.58
            }
            let betAmt = betSizing(pot: pot, legal: legal, fraction: fraction)
            return BotDecision(action: .bet(betAmt), rationale: "Value bet \(situation.madeDetail.vietnameseName)")
        }

        // C-Bet as preflop aggressor on flop
        if state.street == .flop && isPreflopAggressor && !isMultiway {
            let cbetProb = profile.cbetFrequency * (situation.texture.wetness <= 0.35 ? 1.15 : 0.78) * (isInPosition ? 1.15 : 0.85)
            if roll < cbetProb {
                let frac = situation.texture.wetness <= 0.35 ? 0.33 : 0.58
                let betAmt = betSizing(pot: pot, legal: legal, fraction: frac)
                return BotDecision(action: .bet(betAmt), rationale: "C-Bet heads-up flop")
            }
        }

        // Semi-bluff / River blocker bluff
        if !isMultiway && !(activeOpponents.first?.archetype == .callingStation) && !heroIsStation {
            if state.street < .river && (situation.draws.hasFlushDraw || situation.draws.hasOESD) {
                if roll < profile.bluffFrequency * 1.15 {
                    let betAmt = betSizing(pot: pot, legal: legal, fraction: 0.60)
                    return BotDecision(action: .bet(betAmt), rationale: "Semi-bluff with draw")
                }
            }
            // River blocker bluff (Ace or King of board flush suit with missed draw / air)
            if state.street == .river && situation.madeDetail <= .overcards {
                let hasFlushBlocker = hasNutFlushBlocker(holeCards: bot.holeCards, board: state.communityCards)
                let bluffProb = profile.bluffFrequency * (hasFlushBlocker ? 1.25 : 0.45)
                if roll < bluffProb {
                    let betAmt = betSizing(pot: pot, legal: legal, fraction: 0.75)
                    return BotDecision(action: .bet(betAmt), rationale: hasFlushBlocker ? "River blocker bluff" : "Polarized river bluff")
                }
            }
        }

        return BotDecision(action: .check, rationale: "Check pot control / give up")
    }

    // MARK: - Helpers

    private static func openRaiseChips(position: Position, state: GameState, archetype: BotArchetype) -> Int {
        let mult: Double
        if position == .btn {
            mult = 2.5
        } else if position == .sb {
            mult = 3.0
        } else if archetype == .lag {
            mult = 3.0
        } else {
            mult = 2.5
        }
        return max(state.bigBlind * 2, roundTo5(Int(Double(state.bigBlind) * mult)))
    }

    private static func betSizing(pot: Int, legal: LegalActions, fraction: Double) -> Int {
        let raw = roundTo5(Int(Double(pot) * fraction))
        return min(max(raw, legal.minBetOrRaiseTo), legal.maxBetOrRaiseTo)
    }

    private static func raiseSizing(state: GameState, bot: Player, legal: LegalActions, fractionOfPot: Double) -> Int {
        let toCall = max(0, state.currentStreetBet - bot.currentStreetBet)
        let potAfterCall = state.totalPot + toCall
        let target = state.currentStreetBet + roundTo5(Int(Double(potAfterCall) * fractionOfPot))
        return min(max(target, legal.minBetOrRaiseTo), legal.maxBetOrRaiseTo)
    }

    private static func hasNutFlushBlocker(holeCards: [Card], board: [Card]) -> Bool {
        let suitGroups = Dictionary(grouping: board, by: \.suit)
        guard let threeSuit = suitGroups.first(where: { $0.value.count >= 3 })?.key else {
            return false
        }
        return holeCards.contains { $0.suit == threeSuit && ($0.rank == .ace || $0.rank == .king) }
    }

    private static func roundTo5(_ value: Int) -> Int {
        max(5, ((value + 2) / 5) * 5)
    }

    private static func nextUnit(_ rng: inout SeededRNG) -> Double {
        Double(rng.next() & 0xFFFF_FFFF) / Double(UInt32.max)
    }

    private static func buildLegalActions(state: GameState, player: Player) -> LegalActions {
        let toCall = max(0, state.currentStreetBet - player.currentStreetBet)
        let actualCall = min(toCall, player.chips)
        let maxStreet = player.currentStreetBet + player.chips
        let hasActedSinceFull = state.actedSinceLastFullRaise.contains(player.seatIndex)
        let canReopen = !hasActedSinceFull || toCall >= state.lastFullRaiseSize

        if state.currentStreetBet == 0 {
            return LegalActions(
                canFold: false,
                canCheck: true,
                callAmount: 0,
                canBet: player.chips > 0,
                canRaise: false,
                minBetOrRaiseTo: min(state.bigBlind, maxStreet),
                maxBetOrRaiseTo: maxStreet,
                canReopenBetting: true
            )
        }
        let minRaise = min(state.currentStreetBet + max(state.bigBlind, state.lastFullRaiseSize), maxStreet)
        return LegalActions(
            canFold: toCall > 0,
            canCheck: toCall == 0,
            callAmount: actualCall,
            canBet: false,
            canRaise: canReopen && maxStreet > state.currentStreetBet,
            minBetOrRaiseTo: minRaise,
            maxBetOrRaiseTo: maxStreet,
            canReopenBetting: canReopen
        )
    }

    private static func sanitize(_ action: PlayerAction, legal: LegalActions, currentStreetBet: Int) -> PlayerAction {
        switch action {
        case .fold:
            return legal.canFold ? .fold : (legal.canCheck ? .check : .call)
        case .check:
            return legal.canCheck ? .check : .call
        case .call:
            return (legal.canCheck && legal.callAmount == 0) ? .check : .call
        case .bet(let amt):
            if legal.canBet {
                return .bet(min(max(amt, legal.minBetOrRaiseTo), legal.maxBetOrRaiseTo))
            } else if legal.canRaise {
                return .raise(to: min(max(amt, legal.minBetOrRaiseTo), legal.maxBetOrRaiseTo))
            }
            return legal.canCheck ? .check : .call
        case .raise(let total):
            if legal.canRaise {
                return .raise(to: min(max(total, legal.minBetOrRaiseTo), legal.maxBetOrRaiseTo))
            } else if legal.canBet {
                return .bet(min(max(total, legal.minBetOrRaiseTo), legal.maxBetOrRaiseTo))
            }
            return legal.canCheck ? .check : .call
        case .allIn:
            if legal.maxBetOrRaiseTo > currentStreetBet {
                if legal.canBet { return .bet(legal.maxBetOrRaiseTo) }
                if legal.canRaise { return .raise(to: legal.maxBetOrRaiseTo) }
            }
            return legal.canCheck ? .check : .call
        }
    }
}
