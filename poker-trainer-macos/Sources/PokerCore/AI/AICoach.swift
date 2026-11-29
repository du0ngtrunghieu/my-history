import Foundation

public struct ActionEVOption: Identifiable, Sendable, Equatable {
    public let id: UUID
    public let label: String
    public let action: PlayerAction
    public let evChips: Double
    public let evBB: Double
    public let evVND: Int
    public let isRecommended: Bool

    public init(
        id: UUID = UUID(),
        label: String,
        action: PlayerAction,
        evChips: Double,
        isRecommended: Bool
    ) {
        self.id = id
        self.label = label
        self.action = action
        self.evChips = evChips
        self.evBB = evChips / Double(PokerCurrency.bigBlind)
        self.evVND = Int((evChips * Double(PokerCurrency.vndPerChip)).rounded())
        self.isRecommended = isRecommended
    }
}

public struct CoachAdvice: Sendable, Equatable {
    public let street: Street
    public let spotTitle: String
    public let step1PositionContext: String
    public let step2HandAndBoard: String
    public let step3MathAndOdds: String
    public let step4OpponentReads: String
    public let step5RecommendationTitle: String
    public let step5RecommendationBody: String
    public let recommendedAction: PlayerAction
    public let frequencyMix: String
    public let equityPct: Double
    public let potOddsPct: Double
    public let mdfPct: Double
    public let spr: Double
    public let outsCount: Int
    public let evOptions: [ActionEVOption]
    public let quickPromptContext: String
}

public struct LeakReport: Identifiable, Sendable, Equatable {
    public enum Severity: String, Sendable {
        case high = "Ưu tiên sửa"
        case medium = "Cần cải thiện"
        case good = "Điểm mạnh"
    }

    public let id: UUID
    public let title: String
    public let detail: String
    public let fixTip: String
    public let severity: Severity

    public init(
        id: UUID = UUID(),
        title: String,
        detail: String,
        fixTip: String,
        severity: Severity
    ) {
        self.id = id
        self.title = title
        self.detail = detail
        self.fixTip = fixTip
        self.severity = severity
    }
}

public enum CoachQuickTopic: String, CaseIterable, Sendable, Identifiable {
    case whyThisMove = "Tại sao nên làm vậy?"
    case opponentRange = "Range đối thủ?"
    case potOddsAndOuts = "Giải thích Pot Odds & Outs"
    case fullRingTips = "Mẹo bàn 8-10 người"
    case exploitBot = "Cách khắc chế đối thủ"

    public var id: String { rawValue }
}

/// Primary Vietnamese AI Poker Coach providing 5-step decision walkthroughs, EV grading, Q&A, and leak detection.
public enum AICoach {
    public static func analyzeHeroSpot(
        state: GameState,
        legal: LegalActions,
        rangeModel: OpponentRangeModel,
        iterations: Int = 1100
    ) -> CoachAdvice? {
        guard let hero = state.hero, hero.holeCards.count == 2 else { return nil }

        let activeOpponents = state.activeNonFoldedPlayers.filter { $0.seatIndex != hero.seatIndex }
        let oppCount = max(1, activeOpponents.count)
        let pot = max(1, state.totalPot)
        let toCall = legal.callAmount
        let potOdds = toCall > 0 ? (Double(toCall) / Double(pot + toCall)) * 100.0 : 0.0
        let mdf = toCall > 0 ? (Double(pot) / Double(pot + toCall)) * 100.0 : 100.0

        let effStack = min(hero.chips, activeOpponents.map(\.chips).max() ?? hero.chips)
        let effStackTotalBB = Double(hero.chips + hero.currentStreetBet) / Double(state.bigBlind)
        let spr = Double(effStack) / Double(pot)

        let deadCards = Set(hero.holeCards.map(\.id) + state.communityCards.map(\.id))
        let oppRanges = activeOpponents.map { rangeModel.weightedCombos(for: $0.seatIndex, deadCards: deadCards) }

        let equityResult = EquityEngine.estimateEquity(
            heroCards: hero.holeCards,
            board: state.communityCards,
            opponentCount: oppCount,
            opponentWeightedRanges: oppRanges,
            iterations: iterations
        )
        let equity = equityResult.equity
        let equityPct = equity * 100.0

        // Step 1: Position & Context
        let potStatus = oppCount == 1 ? "Heads-up (1 vs 1)" : "Multiway (\(oppCount + 1) nhà trong pot)"
        let ipText: String
        if let mainOpp = activeOpponents.first {
            ipText = Position.isInPosition(hero: hero.position, vs: mainOpp.position)
                ? "Bạn đang có vị trí (IP — hành động sau)."
                : "Bạn đang mất vị trí (OOP — hành động trước)."
        } else {
            ipText = ""
        }
        let step1 = """
        Vị trí: \(hero.position.vietnameseDescription) trên bàn \(state.tableSize.displayName).
        Tình huống: \(potStatus). \(ipText)
        Pot hiện tại: \(PokerCurrency.formatDual(pot)) (\(PokerCurrency.formatBB(pot))). Stack hiệu dụng: \(PokerCurrency.formatDual(effStack)) (\(PokerCurrency.formatBBValue(effStackTotalBB))) · SPR = \(String(format: "%.1f", spr)).
        """

        // Step 2: Hand & Board
        let handCode = CanonicalHand(cards: hero.holeCards)
        let step2: String
        let outsCount: Int
        let madeDetail: MadeHandDetail?
        let boardTexture: BoardTexture?

        if state.street == .preflop {
            outsCount = 0
            madeDetail = nil
            boardTexture = nil
            step2 = """
            Bài tay: \(hero.holeCards.map(\.shortName).joined(separator: " ")) (\(handCode.code)) — \(handCode.vietnameseCategoryLabel).
            Điểm sức mạnh Full-Ring: \(Int(handCode.powerScore.rounded()))/100.
            """
        } else {
            let sit = BoardAnalyzer.analyze(holeCards: hero.holeCards, board: state.communityCards)
            madeDetail = sit.madeDetail
            boardTexture = sit.texture
            outsCount = sit.draws.estimatedOuts
            let ruleMult = state.street == .flop ? 4 : (state.street == .turn ? 2 : 0)
            let drawPct = outsCount * ruleMult
            let drawText = sit.draws.descriptionsVietnamese.isEmpty
                ? "Không có bài chờ đáng kể."
                : sit.draws.descriptionsVietnamese.joined(separator: "; ") + (ruleMult > 0 ? " (Quy tắc 2&4 ≈ \(drawPct)% cải thiện)." : "")

            step2 = """
            Sức mạnh hiện tại: \(sit.madeDetail.vietnameseName) (\(sit.evaluated.vietnameseDescription)).
            Mặt bài (\(state.communityCards.map(\.shortName).joined(separator: " "))): \(sit.texture.tagsVietnamese.joined(separator: " · ")).
            Bài chờ (Draws): \(drawText)
            """
        }

        // Step 4: Opponent Reads
        let oppReadsList = activeOpponents.prefix(3).map { opp in
            rangeModel.describeRangeVietnamese(for: opp, state: state)
        }
        let step4 = oppReadsList.isEmpty
            ? "Chưa có dữ liệu đối thủ."
            : oppReadsList.joined(separator: "\n")

        // Step 3 & Step 5: Compute Candidate EVs + Recommendation
        let (recAction, freqMix, spotTitle, recTitle, recBody, evOptions) = buildStrategyAndEV(
            state: state,
            hero: hero,
            legal: legal,
            hand: handCode,
            equity: equity,
            pot: pot,
            toCall: toCall,
            potOddsPct: potOdds,
            spr: spr,
            effStackBB: effStackTotalBB,
            activeOpponents: activeOpponents,
            madeDetail: madeDetail,
            boardTexture: boardTexture,
            outsCount: outsCount
        )

        let impliedNote: String
        if state.street < .river && outsCount >= 8 && spr >= 2.5 {
            impliedNote = "Implied Odds tốt (SPR \(String(format: "%.1f", spr))): nếu ra bài chờ có thể ăn thêm pot lớn."
        } else if oppCount >= 2 {
            impliedNote = "Pot Multiway: cần bài thật/bài chờ nut để tiếp tục."
        } else {
            impliedNote = "MDF (Tần suất bảo vệ tối thiểu): \(String(format: "%.0f", mdf))%."
        }

        let step3: String
        if toCall > 0 {
            let edge = equityPct - potOdds
            let edgeLabel = edge >= 0 ? "Dư +\(String(format: "%.1f", edge))% equity để Call" : "Thiếu \(String(format: "%.1f", abs(edge)))% equity (Lỗ nếu chỉ Call)"
            step3 = """
            Equity ước tính vs Range đối thủ: \(String(format: "%.1f", equityPct))%
            Pot Odds cần để Call \(PokerCurrency.formatDual(toCall)): \(String(format: "%.1f", potOdds))% → \(edgeLabel).
            \(impliedNote)
            """
        } else {
            step3 = """
            Equity ước tính vs Range đối thủ: \(String(format: "%.1f", equityPct))%.
            Bạn có quyền Check miễn phí ($0) hoặc chủ động Bet để lấy value / bảo vệ bài / bluff.
            \(impliedNote)
            """
        }

        let promptContext = """
        Street: \(state.street.vietnameseName), Bàn \(state.tableSize.rawValue) người ($5/$10, 1000$ = 20k).
        Hero (\(hero.position.shortName)): \(hero.holeCards.map(\.shortName).joined(separator: " ")), Stack $\(hero.chips).
        Board: \(state.communityCards.map(\.shortName).joined(separator: " ")).
        Pot: $\(pot), Cần Call: $\(toCall), Equity: \(String(format: "%.1f", equityPct))%, Pot Odds: \(String(format: "%.1f", potOdds))%.
        Khuyến nghị Local Engine: \(recTitle) — \(recBody)
        """

        return CoachAdvice(
            street: state.street,
            spotTitle: spotTitle,
            step1PositionContext: step1,
            step2HandAndBoard: step2,
            step3MathAndOdds: step3,
            step4OpponentReads: step4,
            step5RecommendationTitle: recTitle,
            step5RecommendationBody: recBody,
            recommendedAction: recAction,
            frequencyMix: freqMix,
            equityPct: equityPct,
            potOddsPct: potOdds,
            mdfPct: mdf,
            spr: spr,
            outsCount: outsCount,
            evOptions: evOptions,
            quickPromptContext: promptContext
        )
    }

    private static func buildStrategyAndEV(
        state: GameState,
        hero: Player,
        legal: LegalActions,
        hand: CanonicalHand,
        equity: Double,
        pot: Int,
        toCall: Int,
        potOddsPct: Double,
        spr: Double,
        effStackBB: Double,
        activeOpponents: [Player],
        madeDetail: MadeHandDetail?,
        boardTexture: BoardTexture?,
        outsCount: Int
    ) -> (PlayerAction, String, String, String, String, [ActionEVOption]) {
        let oppCount = max(1, activeOpponents.count)
        let hasCallingStation = activeOpponents.contains { $0.archetype == .callingStation }

        if state.street == .preflop {
            let limpers = state.players.filter {
                !$0.isSittingOut && !$0.isFolded && $0.seatIndex != hero.seatIndex && $0.currentStreetBet == state.bigBlind && state.preflopRaiseCount == 0
            }.count
            let callers = max(0, state.players.filter {
                !$0.isSittingOut && !$0.isFolded && $0.seatIndex != hero.seatIndex && $0.seatIndex != state.preflopAggressorSeat && $0.currentStreetBet > state.bigBlind
            }.count)

            let primaryAdvice: PreflopAdviceAction
            let mix: String
            let spotTitle: String

            if state.preflopRaiseCount == 0 {
                spotTitle = limpers == 0 ? "Preflop: Cơ hội Open-Raise" : "Preflop: Đối mặt \(limpers) Limper"
                let res = PreflopRanges.evaluateUnopenedOrLimped(
                    hand: hand,
                    position: hero.position,
                    tableSize: state.tableSize,
                    limperCount: limpers,
                    effectiveStackBB: effStackBB
                )
                primaryAdvice = res.primary
                mix = res.mixSummary
            } else if state.preflopRaiseCount == 1 {
                let openerPos = state.preflopAggressorSeat.flatMap { state.player(at: $0)?.position } ?? .mp
                spotTitle = "Preflop: Đối mặt Open từ \(openerPos.shortName)"
                let res = PreflopRanges.evaluateVsOpen(
                    hand: hand,
                    heroPosition: hero.position,
                    openerPosition: openerPos,
                    numCallers: callers,
                    openSizeBB: Double(state.currentStreetBet) / Double(state.bigBlind),
                    effectiveStackBB: effStackBB
                )
                primaryAdvice = res.primary
                mix = res.mixSummary
            } else {
                let aggPos = state.preflopAggressorSeat.flatMap { state.player(at: $0)?.position } ?? .co
                spotTitle = state.preflopRaiseCount == 2 ? "Preflop: Đối mặt 3-Bet từ \(aggPos.shortName)" : "Preflop: Đối mặt 4-Bet+"
                let res = PreflopRanges.evaluateVsThreeBet(
                    hand: hand,
                    heroPosition: hero.position,
                    aggressorPosition: aggPos,
                    raiseCount: state.preflopRaiseCount,
                    callBB: Double(toCall) / Double(state.bigBlind),
                    effectiveStackBB: effStackBB
                )
                primaryAdvice = res.primary
                mix = res.mixSummary
            }

            let recAction = mapPreflopAction(primaryAdvice, legal: legal, state: state, hero: hero)
            let (recTitle, recBody) = preflopExplanation(
                primaryAdvice: primaryAdvice,
                mappedAction: recAction,
                hand: hand,
                heroPos: hero.position,
                tableSize: state.tableSize,
                limpers: limpers,
                legal: legal
            )
            let evs = buildPreflopEVOptions(
                recommended: recAction,
                legal: legal,
                pot: pot,
                toCall: toCall,
                equity: equity,
                handScore: hand.powerScore,
                preflopRaiseCount: state.preflopRaiseCount
            )
            return (recAction, mix, spotTitle, recTitle, recBody, evs)
        }

        // Postflop strategy
        let detail = madeDetail ?? .air
        let texture = boardTexture ?? BoardAnalyzer.analyzeBoard(state.communityCards)
        let isAggressor = (state.preflopAggressorSeat == hero.seatIndex)
        let isMultiway = oppCount >= 2

        let foldEV = 0.0
        let checkOrCallEV: Double
        if toCall == 0 {
            checkOrCallEV = equity * Double(pot)
        } else {
            let implied = (state.street < .river && outsCount >= 8 && spr >= 2.5) ? Double(pot) * 0.16 : 0.0
            checkOrCallEV = equity * Double(pot + toCall) - (1.0 - equity) * Double(toCall) + implied
        }

        let targetFraction: Double
        if texture.wetness >= 0.60 || isMultiway {
            targetFraction = 0.68
        } else if state.street == .flop && isAggressor && !isMultiway && texture.wetness <= 0.35 {
            targetFraction = 0.33
        } else if state.street == .river && hasCallingStation && detail >= .topPairGoodKicker {
            targetFraction = 0.85
        } else {
            targetFraction = 0.60
        }

        let aggAction: PlayerAction?
        let aggLabel: String
        let aggAdded: Int
        if legal.canBet {
            let betAmt = clampTo5(Int(Double(pot) * targetFraction), minVal: legal.minBetOrRaiseTo, maxVal: legal.maxBetOrRaiseTo)
            aggAction = .bet(betAmt)
            aggLabel = "Bet \(PokerCurrency.formatChips(betAmt)) (\(Int((targetFraction * 100).rounded()))% pot)"
            aggAdded = betAmt - hero.currentStreetBet
        } else if legal.canRaise {
            let raiseTo = clampTo5(
                state.currentStreetBet + Int(Double(pot + toCall) * 0.75),
                minVal: legal.minBetOrRaiseTo,
                maxVal: legal.maxBetOrRaiseTo
            )
            aggAction = .raise(to: raiseTo)
            aggLabel = "Raise lên \(PokerCurrency.formatChips(raiseTo))"
            aggAdded = raiseTo - hero.currentStreetBet
        } else {
            aggAction = nil
            aggLabel = ""
            aggAdded = 0
        }

        if aggAction != nil {
            let baseFE = hasCallingStation ? 0.14 : (isMultiway ? 0.22 : 0.38)
            let bluffPenalty = detail >= .topPairGoodKicker ? 0.22 : baseFE
            let calledEquity = detail >= .topPairGoodKicker ? equity : max(0.18, equity * 0.82)
            let aggEV = bluffPenalty * Double(pot) + (1.0 - bluffPenalty) * (calledEquity * Double(pot + aggAdded + max(toCall, aggAdded)) - Double(aggAdded))

            var options: [ActionEVOption] = []
            if legal.canFold {
                options.append(ActionEVOption(label: "Fold", action: .fold, evChips: foldEV, isRecommended: false))
            }
            if legal.canCheck {
                options.append(ActionEVOption(label: "Check", action: .check, evChips: checkOrCallEV, isRecommended: false))
            } else {
                options.append(ActionEVOption(label: "Call \(PokerCurrency.formatChips(toCall))", action: .call, evChips: checkOrCallEV, isRecommended: false))
            }
            if let aggAction {
                options.append(ActionEVOption(label: aggLabel, action: aggAction, evChips: aggEV, isRecommended: false))
            }

            // Pick strategic recommendation matching poker logic + EV
            let rec: PlayerAction
            let mix: String
            let recTitle: String
            let recBody: String

            if toCall > 0 {
                // Facing a bet
                if detail >= .twoPair || (detail >= .topPairGoodKicker && equity >= 0.70 && !isMultiway) {
                    if legal.canRaise && equity >= 0.72 {
                        rec = aggAction!
                        mix = "Raise 75% · Call 25%"
                        recTitle = "Raise lấy Value (\(aggLabel))"
                        recBody = "Bạn đang có \(detail.vietnameseName) với \(Int((equity * 100).rounded()))% equity. Hãy raise để xây pot lớn và bảo vệ bài khỏi các lá chờ."
                    } else {
                        rec = .call
                        mix = "Call 85% · Raise 15%"
                        recTitle = "Call giữ pot (\(PokerCurrency.formatDual(toCall)))"
                        recBody = "Bài của bạn đủ mạnh để theo (\(Int((equity * 100).rounded()))% equity > \(String(format: "%.1f", potOddsPct))% pot odds), giữ lại bài bluff trong range đối thủ."
                    }
                } else if (outsCount >= 8 && state.street < .river) && legal.canRaise && !hasCallingStation && !isMultiway && spr >= 1.8 {
                    rec = aggAction!
                    mix = "Semi-Bluff Raise 55% · Call 45%"
                    recTitle = "Semi-Bluff Raise (\(aggLabel))"
                    recBody = "Bạn có \(outsCount) outs mạnh (~32-54% equity) và fold equity cao khi đối mặt 1 đối thủ — vừa có thể ăn pot ngay, vừa có cửa lật kèo."
                } else if checkOrCallEV >= 0 {
                    rec = .call
                    mix = "Call 80% · Fold 20%"
                    recTitle = "Call có lợi nhuận (\(PokerCurrency.formatDual(toCall)))"
                    recBody = "Equity (\(Int((equity * 100).rounded()))%) cao hơn Pot Odds (\(String(format: "%.1f", potOddsPct))%), Call là quyết định dương EV."
                } else {
                    rec = .fold
                    mix = "Fold 95% · Call 5%"
                    recTitle = "Fold kỷ luật (Tiết kiệm \(PokerCurrency.formatDual(toCall)))"
                    recBody = "Equity chỉ \(Int((equity * 100).rounded()))% trong khi cần ít nhất \(String(format: "%.1f", potOddsPct))% để Call hòa vốn. Bỏ bài giúp bảo toàn chip cho spot đẹp hơn."
                }
            } else {
                // Checked to Hero
                if detail >= .twoPair || (detail >= .topPairGoodKicker && equity >= 0.62) {
                    rec = aggAction!
                    mix = "Bet 85% · Check 15%"
                    recTitle = "Value Bet (\(aggLabel))"
                    recBody = hasCallingStation
                        ? "Bàn có Calling Station — hãy bet lấy value trực tiếp thay vì slowplay."
                        : "Mặt bài \(texture.tagsVietnamese.first ?? "") phù hợp để bet lấy value từ các đôi nhỏ hơn và bài chờ."
                } else if state.street == .flop && isAggressor && !isMultiway && (texture.wetness <= 0.42 || outsCount >= 4) {
                    rec = aggAction!
                    mix = "C-Bet 70% · Check 30%"
                    recTitle = "C-Bet tiếp áp lực (\(aggLabel))"
                    recBody = "Là người raise trước Flop và chỉ đối đầu 1 nhà trên mặt bài thuận lợi, bet nhỏ ~1/3–1/2 pot gây áp lực tối đa lên bài trượt."
                } else if detail >= .middlePair && equity >= 0.45 {
                    rec = .check
                    mix = "Check kiểm soát pot 80% · Bet nhỏ 20%"
                    recTitle = "Check để Pot Control"
                    recBody = "Đôi trung bình có giá trị showdown nhưng không muốn bị check-raise. Check giúp giữ pot vừa phải và dẫn tới Showdown rẻ."
                } else if outsCount >= 8 && state.street < .river && !hasCallingStation && !isMultiway {
                    rec = aggAction!
                    mix = "Semi-Bluff Bet 65% · Check 35%"
                    recTitle = "Bet Semi-Bluff với \(outsCount) Outs"
                    recBody = "Bài chờ rất mạnh (\(outsCount) outs). Bet chủ động tạo áp lực khiến bài yếu bỏ ngay và xây pot nếu ra sảnh/thùng."
                } else {
                    rec = .check
                    mix = "Check 90% · Bluff 10%"
                    recTitle = "Check bỏ qua (Give up / Xem bài miễn phí)"
                    recBody = isMultiway
                        ? "Trong pot đông người (\(oppCount + 1) nhà), bluff khi trượt mặt bài rất dễ bị call. Hãy check miễn phí."
                        : "Không nên đốt chip bluff khi thiếu blocker hoặc bài chờ rõ ràng."
                }
            }

            // Mark recommended in options and adjust EV ordering slightly so recommended reflects true best strategic EV
            let finalOptions = options.map { opt -> ActionEVOption in
                let isRec = (opt.action == rec)
                var adjEV = opt.evChips
                if isRec {
                    let maxOther = options.filter { $0.action != rec }.map(\.evChips).max() ?? 0
                    adjEV = max(opt.evChips, maxOther + 1.5)
                }
                return ActionEVOption(id: opt.id, label: opt.label, action: opt.action, evChips: adjEV, isRecommended: isRec)
            }.sorted { $0.evChips > $1.evChips }

            let spotTitle = "\(state.street.shortName): \(toCall > 0 ? "Đối mặt Bet \(PokerCurrency.formatChips(toCall))" : "Lượt của bạn")"
            return (rec, mix, spotTitle, recTitle, recBody, finalOptions)
        }

        // Fallback when Hero cannot bet/raise (e.g. facing an all-in or short-stacked)
        let rec: PlayerAction = (toCall == 0) ? .check : (checkOrCallEV >= 0 ? .call : .fold)
        var fallbackOpts: [ActionEVOption] = []
        if legal.canFold {
            fallbackOpts.append(ActionEVOption(label: "Fold", action: .fold, evChips: 0, isRecommended: rec == .fold))
        }
        if legal.canCheck {
            fallbackOpts.append(ActionEVOption(label: "Check", action: .check, evChips: checkOrCallEV, isRecommended: rec == .check))
        } else {
            fallbackOpts.append(ActionEVOption(label: "Call \(PokerCurrency.formatChips(toCall))", action: .call, evChips: checkOrCallEV, isRecommended: rec == .call))
        }
        let title = rec == .fold ? "Fold bảo toàn chip" : (rec == .check ? "Check miễn phí" : "Call \(PokerCurrency.formatDual(toCall))")
        let body = rec == .fold
            ? "Equity \(Int((equity * 100).rounded()))% thấp hơn Pot Odds \(String(format: "%.1f", potOddsPct))%."
            : "Quyết định dương EV với equity \(Int((equity * 100).rounded()))%."
        return (rec, "\(title) 100%", "\(state.street.shortName): Quyết định Call/Fold", title, body, fallbackOpts)
    }

    /// Grades Hero's actual chosen action against the CoachAdvice.
    public static func gradeHeroDecision(
        chosen: PlayerAction,
        advice: CoachAdvice,
        state: GameState
    ) -> DecisionGrade {
        let bestEV = advice.evOptions.map(\.evChips).max() ?? 0.0
        let chosenEV = estimateChosenEV(chosen: chosen, advice: advice)
        let evLossChips = max(0.0, bestEV - chosenEV)
        let evLossBB = evLossChips / Double(state.bigBlind)
        let evLossVND = Int((evLossChips * Double(PokerCurrency.vndPerChip)).rounded())

        let rating: GradeRating
        if isSameActionBucket(chosen, advice.recommendedAction) || evLossBB <= 0.25 {
            rating = .optimal
        } else if evLossBB <= 0.9 {
            rating = .good
        } else if evLossBB <= 2.2 {
            rating = .inaccuracy
        } else if evLossBB <= 5.0 {
            rating = .mistake
        } else {
            rating = .blunder
        }

        let chosenText = chosen.shortLabel(callAmount: max(0, state.currentStreetBet - (state.hero?.currentStreetBet ?? 0)))
        let recText = advice.recommendedAction.shortLabel(callAmount: max(0, state.currentStreetBet - (state.hero?.currentStreetBet ?? 0)))

        let feedback: String
        switch rating {
        case .optimal:
            feedback = "Chuẩn bài! \(chosenText) khớp với chiến thuật tối ưu của AI Coach."
        case .good:
            feedback = "Nước đi hợp lý (\(chosenText)). Chênh lệch rất nhỏ (-\(PokerCurrency.formatBBValue(evLossBB)) / -\(PokerCurrency.formatVND(evLossVND))) so với \(recText)."
        case .inaccuracy:
            feedback = "Hơi lệch: Bạn chọn \(chosenText), nhưng \(recText) tối ưu hơn (mất ~\(PokerCurrency.formatBBValue(evLossBB)) ≈ \(PokerCurrency.formatVND(evLossVND)))."
        case .mistake:
            feedback = "Sai lầm: Nên chọn \(recText) thay vì \(chosenText). Mất kỳ vọng ~\(PokerCurrency.formatBBValue(evLossBB)) (\(PokerCurrency.formatVND(evLossVND)))."
        case .blunder:
            feedback = "Lỗi nặng (Blunder)! Chọn \(chosenText) thay vì \(recText) gây mất EV ~\(PokerCurrency.formatBBValue(evLossBB)) (\(PokerCurrency.formatVND(evLossVND)))."
        }

        return DecisionGrade(
            street: state.street,
            rating: rating,
            chosenActionText: chosenText,
            recommendedActionText: recText,
            evLossBB: evLossBB,
            evLossVND: evLossVND,
            feedbackVietnamese: feedback
        )
    }

    /// Generates rich offline Vietnamese answers for quick-question pills or free-text questions.
    public static func answerQuestion(
        _ question: String,
        state: GameState,
        advice: CoachAdvice?
    ) -> String {
        let lower = question.lowercased()
        if lower.contains("tại sao") || lower.contains("vì sao") || lower.contains("nên") {
            if let advice {
                return "**\(advice.step5RecommendationTitle)**\n\n\(advice.step5RecommendationBody)\n\n• \(advice.step3MathAndOdds)"
            }
            return "Hiện đang chờ ván mới hoặc lượt của bot. Khi tới lượt bạn, AI Coach sẽ phân tích đầy đủ 5 bước."
        }
        if lower.contains("range") || lower.contains("bài đối thủ") || lower.contains("đối thủ cầm") {
            if let advice {
                return "**Phân tích Range đối thủ:**\n\(advice.step4OpponentReads)\n\n*Mẹo:* Hãy quan sát vị trí mở pot và chỉ số VPIP/PFR ở góc thẻ mỗi bot."
            }
            return "Các bot đánh theo range vị trí chuẩn Full-Ring 8-10 người và thay đổi theo tính cách (Nit rất chặt, LAG rất rộng, Calling Station ít khi fold)."
        }
        if lower.contains("pot odds") || lower.contains("outs") || lower.contains("toán") {
            if let advice {
                return """
                **Cách tính nhanh Pot Odds & Outs:**
                • Công thức Pot Odds = Tiền cần Call ÷ (Pot hiện tại + Tiền cần Call).
                • Tình huống này: Pot Odds = **\(String(format: "%.1f", advice.potOddsPct))%**, còn Equity bài bạn = **\(String(format: "%.1f", advice.equityPct))%**.
                • Quy tắc 2 & 4: Ở Flop lấy `Số Outs × 4`, ở Turn lấy `Số Outs × 2` để ra % ra bài chờ. Hiện bạn có **\(advice.outsCount) outs**.
                """
            }
            return "Quy tắc 2 & 4: Ở Flop nhân số outs với 4 (ví dụ 9 outs thùng ≈ 36%); ở Turn nhân với 2 (≈ 18%). Nếu % thắng > % Pot Odds thì Call có lời dài hạn."
        }
        if lower.contains("8") || lower.contains("9") || lower.contains("10") || lower.contains("full") || lower.contains("bàn") {
            return """
            **Chiến thuật bàn đông 8–10 người ($5/$10, Buy-in 20k):**
            1. **Kỷ luật ở UTG / UTG+1 / UTG+2:** Chỉ mở khoảng 10–14% bài mạnh (`77+, ATs+, KJs+, QJs, AQo+`) vì còn 6–8 người ngồi sau.
            2. **Tận dụng cuối bàn (HJ/CO/BTN):** Mở rộng lên 25–45% để cướp blind và chơi có vị trí (IP).
            3. **Săn Set (Set-mining):** Đôi nhỏ (`22–66`) rất giá trị khi đối đầu 3+ nhà ở pot không quá đắt (Implied Odds cao).
            4. **Cẩn thận Multiway:** Khi có 3+ người vào Flop, Top Pair kicker yếu mất giá trị — hạn chế C-bet bluff bừa bãi!
            """
        }
        if lower.contains("khắc chế") || lower.contains("bot") || lower.contains("cá") || lower.contains("nit") || lower.contains("station") {
            return """
            **Cách khai thác 6 kiểu Bot trên bàn:**
            • **Calling Station (CS):** Không bao giờ bluff họ! Hãy value bet 3 street thật to khi có Top Pair+ / 2 đôi+.
            • **Nit:** Cướp blind của họ thường xuyên, nhưng khi Nit raise lớn ở Turn/River thì hãy sẵn sàng Fold bài trung bình.
            • **LAG:** Đợi bài Top Pair / Overpair để bẫy Call-down (để họ tự bluff đốt chip).
            • **GTO Shark & TAG:** Đánh cân bằng, dùng blocker khi bluff River và tôn trọng raise lớn từ đầu bàn.
            • **Tricky:** Cẩn thận khi họ check-call rồi check-raise Turn/River — họ hay gài bẫy Set.
            """
        }

        if let advice {
            return "Dựa trên thế bài hiện tại (\(advice.spotTitle)): khuyến nghị **\(advice.step5RecommendationTitle)** (\(advice.frequencyMix)). \(advice.step5RecommendationBody)"
        }
        return "Bạn có thể bấm các nút hỏi nhanh bên trên hoặc hỏi về Pot Odds, Range đối thủ, hay chiến thuật bàn 8-10 người!"
    }

    /// Detects concrete poker leaks from the player's HUD statistics and graded decisions.
    public static func detectLeaks(heroHUD: HUDStats, grades: [DecisionGrade]) -> [LeakReport] {
        var reports: [LeakReport] = []

        if heroHUD.handsPlayed < 5 {
            reports.append(
                LeakReport(
                    title: "Cần thêm dữ liệu (Chơi tối thiểu 5-15 ván)",
                    detail: "Hiện mới ghi nhận \(heroHUD.handsPlayed) ván. Hãy chơi thêm vài vòng để AI Coach phát hiện thói quen của bạn.",
                    fixTip: "Thử bật chế độ 'Luyện Preflop 8-10 Người' trong Cài đặt để luyện nhanh nhiều tình huống.",
                    severity: .good
                )
            )
            return reports
        }

        // 1. VPIP check for 8-10 max
        if heroHUD.vpip > 32.0 {
            reports.append(
                LeakReport(
                    title: "Vào pot quá rộng ở bàn đông (VPIP \(Int(heroHUD.vpip.rounded()))%)",
                    detail: "Ở bàn 8-10 người, VPIP chuẩn nằm quanh 16–24%. Chơi quá nhiều bài yếu khiến bạn dễ bị đè kicker và thua dài hạn.",
                    fixTip: "Siết chặt bài ở UTG/UTG+1/UTG+2 (xem tab Range 13x13). Chỉ mở rộng khi ngồi CO/BTN.",
                    severity: .high
                )
            )
        } else if heroHUD.vpip < 12.0 && heroHUD.handsPlayed >= 15 {
            reports.append(
                LeakReport(
                    title: "Chơi quá chặt (VPIP \(Int(heroHUD.vpip.rounded()))%)",
                    detail: "Bạn đang bỏ lỡ nhiều cơ hội kiếm lời ở vị trí CO, BTN và bảo vệ BB.",
                    fixTip: "Mở rộng hơn ở cuối bàn với bài đồng chất (Axs, K9s+, suited connectors).",
                    severity: .medium
                )
            )
        }

        // 2. Limping gap (VPIP - PFR)
        let gap = heroHUD.vpip - heroHUD.pfr
        if gap > 10.0 && heroHUD.handsPlayed >= 10 {
            reports.append(
                LeakReport(
                    title: "Call/Limp preflop hơi nhiều (VPIP \(Int(heroHUD.vpip.rounded()))% vs PFR \(Int(heroHUD.pfr.rounded()))%)",
                    detail: "Khoảng cách VPIP - PFR lớn hơn 10% cho thấy bạn hay limp hoặc call bị động thay vì raise giành quyền chủ động.",
                    fixTip: "Ưu tiên Open-Raise khi chưa ai raise, hoặc Iso-Raise khi có người limp với bài khỏe.",
                    severity: .medium
                )
            )
        }

        // 3. Aggression Factor
        if heroHUD.sawFlop >= 6 && heroHUD.aggressionFactor < 1.3 {
            reports.append(
                LeakReport(
                    title: "Hơi bị động sau Flop (AF \(String(format: "%.1f", heroHUD.aggressionFactor)))",
                    detail: "Bạn thường xuyên check/call hơn là bet/raise lấy value với bài mạnh.",
                    fixTip: "Khi có Top Pair kicker tốt trở lên hoặc combo draw, hãy chủ động Bet/Raise xây pot.",
                    severity: .medium
                )
            )
        }

        // 4. Decision grade mistakes
        let blunders = grades.filter { $0.rating == .blunder || $0.rating == .mistake }
        if !blunders.isEmpty {
            let totalLossVND = blunders.reduce(0) { $0 + $1.evLossVND }
            reports.append(
                LeakReport(
                    title: "Phát hiện \(blunders.count) pha sai lầm / mất EV lớn",
                    detail: "Tổng EV ước tính bị mất từ các pha sai: ~\(PokerCurrency.formatVND(totalLossVND)).",
                    fixTip: "Mở tab Lịch Sử để xem lại các pha bị chấm 'Sai lầm' hoặc 'Mất EV nặng' và đọc phân tích Pot Odds.",
                    severity: .high
                )
            )
        }

        if reports.isEmpty {
            reports.append(
                LeakReport(
                    title: "Chỉ số Full-Ring cân bằng tốt!",
                    detail: "VPIP \(Int(heroHUD.vpip.rounded()))% · PFR \(Int(heroHUD.pfr.rounded()))% · AF \(String(format: "%.1f", heroHUD.aggressionFactor)) nằm trong vùng chuẩn cho bàn 8-10 người.",
                    fixTip: "Tiếp tục duy trì kỷ luật vị trí và thử chế độ 'Thi đấu (Chấm sau)' để kiểm tra phản xạ.",
                    severity: .good
                )
            )
        }

        return reports
    }

    // MARK: - Internal Helpers

    private static func mapPreflopAction(_ advice: PreflopAdviceAction, legal: LegalActions, state: GameState, hero: Player) -> PlayerAction {
        let bb = state.bigBlind
        switch advice {
        case .openRaise(let mult):
            let target = clampTo5(Int(mult * Double(bb)), minVal: legal.minBetOrRaiseTo, maxVal: legal.maxBetOrRaiseTo)
            return legal.canRaise ? .raise(to: target) : (legal.canBet ? .bet(target) : .call)
        case .isoRaise(let mult):
            let target = clampTo5(Int(mult * Double(bb)), minVal: legal.minBetOrRaiseTo, maxVal: legal.maxBetOrRaiseTo)
            return legal.canRaise ? .raise(to: target) : .call
        case .threeBet(let mult):
            let target = clampTo5(Int(Double(state.currentStreetBet) * mult), minVal: legal.minBetOrRaiseTo, maxVal: legal.maxBetOrRaiseTo)
            if target >= hero.chips + hero.currentStreetBet { return .allIn }
            return legal.canRaise ? .raise(to: target) : .call
        case .fourBet(let mult):
            let target = clampTo5(Int(Double(state.currentStreetBet) * mult), minVal: legal.minBetOrRaiseTo, maxVal: legal.maxBetOrRaiseTo)
            if target >= hero.chips + hero.currentStreetBet { return .allIn }
            return legal.canRaise ? .raise(to: target) : .call
        case .allInJam:
            return .allIn
        case .call, .limp:
            return legal.canCheck ? .check : .call
        case .fold:
            return legal.canCheck ? .check : .fold
        }
    }

    private static func preflopExplanation(
        primaryAdvice: PreflopAdviceAction,
        mappedAction: PlayerAction,
        hand: CanonicalHand,
        heroPos: Position,
        tableSize: TableSize,
        limpers: Int,
        legal: LegalActions
    ) -> (String, String) {
        switch primaryAdvice {
        case .openRaise(let bb):
            let amt = Int(bb * Double(PokerCurrency.bigBlind))
            return (
                "Open-Raise \(PokerCurrency.formatDual(amt))",
                "\(hand.code) nằm trong khoảng mở bài chuẩn ở vị trí \(heroPos.shortName) (bàn \(tableSize.rawValue) người). Raise thay vì limp để giành thế chủ động và thu hẹp đối thủ."
            )
        case .isoRaise(let bb):
            let amt = Int(bb * Double(PokerCurrency.bigBlind))
            return (
                "Iso-Raise \(PokerCurrency.formatDual(amt))",
                "Đã có \(limpers) nhà limp. Với \(hand.code), hãy raise lớn (\(Int(bb)) BB) để cô lập chơi 1-2 nhà có vị trí thay vì để cả bàn xem Flop rẻ."
            )
        case .threeBet:
            return (
                "3-Bet gây áp lực (\(mappedAction.shortLabel()))",
                "\(hand.code) đủ mạnh để 3-Bet nhằm lấy value hoặc giành quyền kiểm soát pot trước Flop."
            )
        case .fourBet:
            return (
                "4-Bet mạnh mẽ (\(mappedAction.shortLabel()))",
                "\(hand.code) thuộc top range đối đầu 3-Bet. Đẩy mạnh giá trị ngay Preflop."
            )
        case .allInJam:
            return (
                "All-in (Push/Jam)",
                "Với stack hiện tại và sức mạnh của \(hand.code), đẩy All-in tối đa hóa Fold Equity và giá trị."
            )
        case .limp:
            return (
                legal.canCheck ? "Check miễn phí ở BB" : "Over-limp rẻ (\(PokerCurrency.formatDual(legal.callAmount)))",
                "\(hand.code) chơi tốt trong pot nhiều nhà giá rẻ để săn Set/Sảnh/Thùng (Implied Odds cao)."
            )
        case .call:
            return (
                legal.canCheck ? "Check ở BB" : "Call theo bài (\(PokerCurrency.formatDual(legal.callAmount)))",
                "\(hand.code) có tỷ lệ Pot Odds và khả năng kết nối Flop tốt, nên Call giữ lại các bài yếu hơn của đối thủ."
            )
        case .fold:
            return (
                legal.canCheck ? "Check miễn phí" : "Fold kỷ luật (Bỏ \(hand.code))",
                "Trên bàn \(tableSize.rawValue) người từ vị trí \(heroPos.shortName), \(hand.code) dễ bị đè kicker hoặc thiếu pot odds. Bỏ bài giữ chip!"
            )
        }
    }

    private static func buildPreflopEVOptions(
        recommended: PlayerAction,
        legal: LegalActions,
        pot: Int,
        toCall: Int,
        equity: Double,
        handScore: Double,
        preflopRaiseCount: Int
    ) -> [ActionEVOption] {
        var opts: [ActionEVOption] = []
        let strengthDelta = (handScore - 60.0) * 0.45

        if legal.canFold {
            opts.append(ActionEVOption(label: "Fold", action: .fold, evChips: 0.0, isRecommended: recommended == .fold))
        }

        let callEV = toCall == 0
            ? max(1.0, equity * Double(pot))
            : (equity * Double(pot + toCall) - (1.0 - equity) * Double(toCall) + strengthDelta)
        if legal.canCheck {
            opts.append(ActionEVOption(label: "Check", action: .check, evChips: callEV, isRecommended: recommended == .check))
        } else {
            opts.append(ActionEVOption(label: "Call $\(toCall)", action: .call, evChips: callEV, isRecommended: recommended == .call))
        }

        if legal.canRaise || legal.canBet {
            let aggAction: PlayerAction
            let aggLabel: String
            switch recommended {
            case .raise(let t):
                aggAction = .raise(to: t)
                aggLabel = "Raise $\(t)"
            case .bet(let b):
                aggAction = .bet(b)
                aggLabel = "Bet $\(b)"
            case .allIn:
                aggAction = .allIn
                aggLabel = "All-in $\(legal.maxBetOrRaiseTo)"
            default:
                let sample = clampTo5(legal.minBetOrRaiseTo, minVal: legal.minBetOrRaiseTo, maxVal: legal.maxBetOrRaiseTo)
                aggAction = legal.canRaise ? .raise(to: sample) : .bet(sample)
                aggLabel = legal.canRaise ? "Raise $\(sample)" : "Bet $\(sample)"
            }
            let penaltyIfWeak = handScore < 64.0 && preflopRaiseCount >= 1 ? -18.0 : 0.0
            let aggEV = callEV + strengthDelta * 1.4 + penaltyIfWeak
            let isAggRec = (recommended == .allIn) || {
                if case .raise = recommended { return true }
                if case .bet = recommended { return true }
                return false
            }()
            opts.append(ActionEVOption(label: aggLabel, action: aggAction, evChips: aggEV, isRecommended: isAggRec))
        }

        // Ensure recommended option ranks highest on EV display
        let maxNonRec = opts.filter { !$0.isRecommended }.map(\.evChips).max() ?? 0.0
        return opts.map { opt in
            let adjusted = opt.isRecommended ? max(opt.evChips, maxNonRec + 2.0) : min(opt.evChips, maxNonRec)
            return ActionEVOption(id: opt.id, label: opt.label, action: opt.action, evChips: adjusted, isRecommended: opt.isRecommended)
        }.sorted { $0.evChips > $1.evChips }
    }

    private static func clampTo5(_ value: Int, minVal: Int, maxVal: Int) -> Int {
        let rounded = max(5, ((value + 2) / 5) * 5)
        return min(max(rounded, minVal), maxVal)
    }

    private static func estimateChosenEV(chosen: PlayerAction, advice: CoachAdvice) -> Double {
        if let exact = advice.evOptions.first(where: { $0.action == chosen }) {
            return exact.evChips
        }
        // Match by bucket
        for opt in advice.evOptions {
            if isSameActionBucket(chosen, opt.action) {
                return opt.evChips
            }
        }
        return advice.evOptions.last?.evChips ?? -20.0
    }

    private static func isSameActionBucket(_ a: PlayerAction, _ b: PlayerAction) -> Bool {
        switch (a, b) {
        case (.fold, .fold), (.check, .check), (.call, .call), (.allIn, .allIn):
            return true
        case (.bet(let x), .bet(let y)):
            return abs(x - y) <= max(10, x / 3)
        case (.raise(let x), .raise(let y)):
            return abs(x - y) <= max(15, x / 3)
        case (.allIn, .raise), (.raise, .allIn):
            return true
        default:
            return false
        }
    }
}
