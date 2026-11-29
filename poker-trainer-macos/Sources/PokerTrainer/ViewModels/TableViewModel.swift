import Foundation
import SwiftUI
import PokerCore

enum SidebarTab: String, CaseIterable, Identifiable {
    case coach = "Trợ Lý AI"
    case range = "Range 13×13"
    case history = "Lịch Sử"
    case ledger = "Sổ Tiền"

    var id: String { rawValue }

    var iconName: String {
        switch self {
        case .coach: "brain.head.profile"
        case .range: "square.grid.3x3.fill"
        case .history: "clock.arrow.circlepath"
        case .ledger: "banknote.fill"
        }
    }
}

struct CoachChatMessage: Identifiable, Equatable {
    let id = UUID()
    let isUser: Bool
    let text: String
    let timestamp = Date()
}

@MainActor
final class TableViewModel: ObservableObject {
    @Published var gameState: GameState
    @Published var config: GameConfig
    @Published var stats: SessionStats
    @Published var handHistory: [HandRecord]
    @Published var currentAdvice: CoachAdvice?
    @Published var isAnalyzingCoach: Bool = false
    @Published var geminiDeepInsight: String?
    @Published var isLoadingGeminiDeepInsight: Bool = false
    @Published var lastDecisionGrade: DecisionGrade?
    @Published var qaMessages: [CoachChatMessage] = []
    @Published var isAskingLLM: Bool = false
    @Published var examHintRevealed: Bool = false
    @Published var raiseSliderValue: Double = 30
    @Published var selectedSidebarTab: SidebarTab = .coach
    @Published var isSidebarVisible: Bool = true
    @Published var showSettingsSheet: Bool = false
    @Published var selectedRangePosition: Position = .utg
    @Published var currentHandHeroGrades: [DecisionGrade] = []

    private var engine: PokerEngine
    private var rangeModel = OpponentRangeModel()
    private let store: SessionStore
    private var sessionToken = UUID()
    private var botLoopTask: Task<Void, Never>?
    private var coachTask: Task<Void, Never>?
    private var geminiDeepTask: Task<Void, Never>?
    private var heroStartingChipsThisHand: Int = PokerCurrency.buyInChips

    init(store: SessionStore = SessionStore()) {
        self.store = store
        let loadedConfig = store.loadConfig()
        let loadedStats = store.loadStats()
        let loadedHistory = store.loadHandHistory()

        self.config = loadedConfig
        self.stats = loadedStats
        self.handHistory = loadedHistory
        self.engine = PokerEngine(tableSize: loadedConfig.tableSize)
        self.gameState = engine.state

        let llmNote = loadedConfig.llmConfig.enabled
            ? "Đang kết nối trực tiếp với \(loadedConfig.llmConfig.provider.rawValue) (\(loadedConfig.llmConfig.modelName))."
            : "Đang chạy ở chế độ AI Coach Offline."

        self.qaMessages = [
            CoachChatMessage(
                isUser: false,
                text: "Chào bạn! Tôi là Trợ Lý AI Poker ($5/$10 · 1 Buy-in = 1,000 chip = 20k VND). \(llmNote) Bạn có thể xem hướng dẫn 5 bước, bấm phân tích sâu Gemini hoặc hỏi bất kỳ câu hỏi nào."
            )
        ]

        startNewHand()
    }

    var isHeroTurn: Bool {
        guard !gameState.isHandFinished,
              let actor = gameState.currentActorSeatIndex,
              let hero = gameState.hero else { return false }
        return actor == hero.seatIndex
    }

    var heroLegalActions: LegalActions {
        guard let hero = gameState.hero else {
            return LegalActions(
                canFold: false, canCheck: false, callAmount: 0,
                canBet: false, canRaise: false,
                minBetOrRaiseTo: 0, maxBetOrRaiseTo: 0, canReopenBetting: false
            )
        }
        return engine.legalActions(for: hero.seatIndex)
    }

    var heroNetSessionChips: Int {
        gameState.hero?.netProfitChips ?? stats.heroNetChips
    }

    var heroCurrentMadeHandText: String? {
        guard let hero = gameState.hero,
              hero.holeCards.count == 2,
              !hero.isFolded,
              gameState.communityCards.count >= 3 else {
            return nil
        }
        let sit = BoardAnalyzer.analyze(holeCards: hero.holeCards, board: gameState.communityCards)
        return sit.madeDetail.vietnameseName
    }

    // MARK: - Table Lifecycle

    func startNewHand() {
        cancelBackgroundWork()
        sessionToken = UUID()

        if let hero = engine.state.hero, hero.chips < PokerCurrency.bigBlind {
            // Auto keep hero alive only if explicitly triggered via rebuy, otherwise let UI offer Rebuy button
            return
        }

        currentAdvice = nil
        geminiDeepInsight = nil
        isLoadingGeminiDeepInsight = false
        lastDecisionGrade = nil
        examHintRevealed = false
        currentHandHeroGrades = []

        let newState = engine.startNewHand(
            drillMode: config.drillMode,
            autoRebuyBots: config.autoRebuyBots
        )
        rangeModel.resetForNewHand(players: newState.players)
        gameState = newState
        heroStartingChipsThisHand = newState.hero?.chips ?? PokerCurrency.buyInChips
        if let heroPos = newState.hero?.position, heroPos != .bb {
            selectedRangePosition = heroPos
        }

        SoundManager.shared.play(.deal, enabled: config.soundEnabled)
        driveNextTurn()
    }

    func switchTableSize(_ newSize: TableSize) {
        guard newSize != config.tableSize else { return }
        config.tableSize = newSize
        store.saveConfig(config)
        cancelBackgroundWork()
        sessionToken = UUID()
        engine.resetTable(tableSize: newSize)
        startNewHand()
    }

    func applyUpdatedConfig(_ updated: GameConfig) {
        let sizeChanged = updated.tableSize != config.tableSize
        let drillChanged = updated.drillMode != config.drillMode
        config = updated
        store.saveConfig(updated)
        if sizeChanged {
            cancelBackgroundWork()
            sessionToken = UUID()
            engine.resetTable(tableSize: updated.tableSize)
            startNewHand()
        } else if drillChanged && gameState.isHandFinished {
            startNewHand()
        }
    }

    func rebuyHero() {
        guard let heroSeat = gameState.hero?.seatIndex else { return }
        engine.rebuy(seatIndex: heroSeat, amount: PokerCurrency.buyInChips)
        stats.heroBuyIns += 1
        store.saveStats(stats)
        gameState = engine.state
        SoundManager.shared.play(.chip, enabled: config.soundEnabled)
        if gameState.isHandFinished {
            startNewHand()
        }
    }

    func topUpHero() {
        guard let hero = gameState.hero, hero.chips < PokerCurrency.buyInChips else { return }
        engine.topUpToFullBuyIn(seatIndex: hero.seatIndex)
        gameState = engine.state
        SoundManager.shared.play(.chip, enabled: config.soundEnabled)
    }

    func resetSession() {
        cancelBackgroundWork()
        sessionToken = UUID()
        store.clearSessionData()
        stats = SessionStats()
        handHistory = []
        engine.resetTable(tableSize: config.tableSize)
        startNewHand()
    }

    // MARK: - Hero Actions

    func performHeroAction(_ action: PlayerAction) {
        guard isHeroTurn, let hero = gameState.hero else { return }

        // Grade hero's decision using current CoachAdvice (or compute quickly if still analyzing)
        var adviceForGrading = currentAdvice
        if adviceForGrading == nil {
            adviceForGrading = AICoach.analyzeHeroSpot(
                state: gameState,
                legal: heroLegalActions,
                rangeModel: rangeModel,
                iterations: 450
            )
        }

        var grade: DecisionGrade?
        if let adviceForGrading {
            let computedGrade = AICoach.gradeHeroDecision(chosen: action, advice: adviceForGrading, state: gameState)
            grade = computedGrade
            lastDecisionGrade = computedGrade
            currentHandHeroGrades.append(computedGrade)
            stats.decisionGrades.append(computedGrade)
        }

        let streetBefore = gameState.street
        let raiseCountBefore = gameState.preflopRaiseCount
        let boardBefore = gameState.communityCards

        rangeModel.updateAfterAction(
            seatIndex: hero.seatIndex,
            action: action,
            street: streetBefore,
            position: hero.position,
            archetype: nil,
            preflopRaiseCountBefore: raiseCountBefore,
            board: boardBefore
        )

        playActionSound(action)
        let transition = engine.apply(action: action, by: hero.seatIndex, coachGrade: grade)
        gameState = engine.state
        currentAdvice = nil
        geminiDeepInsight = nil
        isLoadingGeminiDeepInsight = false
        geminiDeepTask?.cancel()
        examHintRevealed = false

        handleTransition(transition)
    }

    // MARK: - Keyboard Shortcuts

    func handleKeyboardShortcut(_ key: KeyEquivalent) -> Bool {
        if gameState.isHandFinished {
            if key == .space {
                if (gameState.hero?.chips ?? 0) >= PokerCurrency.bigBlind {
                    startNewHand()
                } else {
                    rebuyHero()
                }
                return true
            }
            return false
        }

        guard isHeroTurn else { return false }
        let legal = heroLegalActions
        switch key {
        case "f", "F":
            if legal.canFold { performHeroAction(.fold); return true }
        case "c", "C":
            if legal.canCheck { performHeroAction(.check); return true }
            performHeroAction(.call); return true
        case "r", "R":
            if legal.canBet {
                performHeroAction(.bet(Int(raiseSliderValue.rounded())))
                return true
            } else if legal.canRaise {
                performHeroAction(.raise(to: Int(raiseSliderValue.rounded())))
                return true
            }
        case "a", "A":
            if legal.canIncreaseBet {
                performHeroAction(.allIn)
                return true
            }
        default:
            break
        }
        return false
    }

    // MARK: - Q&A Coach

    func askQuickTopic(_ topic: CoachQuickTopic) {
        askQuestion(topic.rawValue)
    }

    func askQuestion(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        qaMessages.append(CoachChatMessage(isUser: true, text: trimmed))
        let snapshot = gameState
        let adviceSnap = currentAdvice
        let llmCfg = config.llmConfig

        if llmCfg.enabled {
            isAskingLLM = true
            let context = adviceSnap?.quickPromptContext ?? "Bàn \(snapshot.tableSize.rawValue) người ($5/$10), Street \(snapshot.street.vietnameseName), Pot $\(snapshot.totalPot)."
            Task { [weak self] in
                guard let self else { return }
                let answer: String
                do {
                    answer = try await LLMCoachClient.ask(question: trimmed, handContext: context, config: llmCfg)
                } catch {
                    let fallback = AICoach.answerQuestion(trimmed, state: snapshot, advice: adviceSnap)
                    answer = "*(LLM chưa kết nối: \(error.localizedDescription) — dùng Trợ lý Local)*\n\n\(fallback)"
                }
                self.qaMessages.append(CoachChatMessage(isUser: false, text: answer))
                self.isAskingLLM = false
            }
        } else {
            let answer = AICoach.answerQuestion(trimmed, state: snapshot, advice: adviceSnap)
            qaMessages.append(CoachChatMessage(isUser: false, text: answer))
        }
    }

    // MARK: - Turn Driver & Background AI

    private func driveNextTurn() {
        if gameState.isHandFinished {
            finalizeFinishedHand()
            return
        }

        if gameState.isRunoutPending {
            scheduleRunoutStep()
            return
        }

        guard let actorSeat = gameState.currentActorSeatIndex else {
            finalizeFinishedHand()
            return
        }

        if let hero = gameState.hero, actorSeat == hero.seatIndex {
            prepareHeroTurn()
        } else {
            scheduleBotTurn(seatIndex: actorSeat)
        }
    }

    private func prepareHeroTurn() {
        let legal = heroLegalActions
        if legal.canIncreaseBet {
            let suggestedDefault = min(
                legal.maxBetOrRaiseTo,
                max(legal.minBetOrRaiseTo, gameState.street == .preflop ? PokerCurrency.bigBlind * 3 : max(legal.minBetOrRaiseTo, gameState.totalPot / 2))
            )
            raiseSliderValue = Double(((suggestedDefault + 2) / 5) * 5)
        } else {
            raiseSliderValue = Double(legal.minBetOrRaiseTo)
        }

        coachTask?.cancel()
        isAnalyzingCoach = true
        let token = sessionToken
        let handNo = gameState.handNumber
        let stateSnap = gameState
        let rangeSnap = rangeModel

        coachTask = Task.detached(priority: .userInitiated) {
            let advice = AICoach.analyzeHeroSpot(
                state: stateSnap,
                legal: legal,
                rangeModel: rangeSnap,
                iterations: 1000
            )
            await MainActor.run { [weak self] in
                guard let self,
                      self.sessionToken == token,
                      self.gameState.handNumber == handNo,
                      self.isHeroTurn else { return }
                self.currentAdvice = advice
                self.isAnalyzingCoach = false
                if let rec = advice?.recommendedAction {
                    switch rec {
                    case .bet(let amt), .raise(to: let amt):
                        self.raiseSliderValue = Double(min(max(amt, legal.minBetOrRaiseTo), legal.maxBetOrRaiseTo))
                    default:
                        break
                    }
                }
                if self.config.llmConfig.enabled && self.config.llmConfig.autoDeepAnalyzeOnHeroTurn {
                    self.requestGeminiDeepAnalysis()
                }
            }
        }
    }

    func requestGeminiDeepAnalysis() {
        guard config.llmConfig.enabled else { return }
        guard let advice = currentAdvice else { return }
        geminiDeepTask?.cancel()
        isLoadingGeminiDeepInsight = true

        let token = sessionToken
        let handNo = gameState.handNumber
        let llmCfg = config.llmConfig
        let context = """
        \(advice.quickPromptContext)
        Bước 1 (Vị trí & SPR): \(advice.step1PositionContext)
        Bước 2 (Bài & Board): \(advice.step2HandAndBoard)
        Bước 3 (Toán học): \(advice.step3MathAndOdds)
        Bước 4 (Đối thủ): \(advice.step4OpponentReads)
        """
        let prompt = "Hãy giải thích ngắn gọn (tối đa 4 gạch đầu dòng) lý do chiến thuật tối ưu cho tình huống này, lưu ý các bẫy cần tránh ở vòng tiếp theo và cách khai thác đối thủ đang có mặt trong pot."

        geminiDeepTask = Task { [weak self] in
            guard let self else { return }
            let result: String
            do {
                result = try await LLMCoachClient.ask(question: prompt, handContext: context, config: llmCfg)
            } catch {
                result = "Không thể gọi \(llmCfg.modelName): \(error.localizedDescription)"
            }
            guard !Task.isCancelled,
                  self.sessionToken == token,
                  self.gameState.handNumber == handNo else { return }
            self.geminiDeepInsight = result
            self.isLoadingGeminiDeepInsight = false
        }
    }

    private func scheduleBotTurn(seatIndex: Int) {
        botLoopTask?.cancel()
        let token = sessionToken
        let handNo = gameState.handNumber
        let delayNS = UInt64(config.botSpeed.delaySeconds * 1_000_000_000)
        let stateSnap = gameState
        let rangeSnap = rangeModel

        botLoopTask = Task.detached(priority: .userInitiated) {
            async let computedDecision: BotDecision = BotAI.decideAction(
                state: stateSnap,
                seatIndex: seatIndex,
                rangeModel: rangeSnap,
                equityIterations: 520
            )
            try? await Task.sleep(nanoseconds: delayNS)
            let decision = await computedDecision

            await MainActor.run { [weak self] in
                guard let self,
                      !Task.isCancelled,
                      self.sessionToken == token,
                      self.gameState.handNumber == handNo,
                      !self.gameState.isHandFinished,
                      self.gameState.currentActorSeatIndex == seatIndex else { return }

                if let bot = self.gameState.player(at: seatIndex) {
                    self.rangeModel.updateAfterAction(
                        seatIndex: seatIndex,
                        action: decision.action,
                        street: self.gameState.street,
                        position: bot.position,
                        archetype: bot.archetype,
                        preflopRaiseCountBefore: self.gameState.preflopRaiseCount,
                        board: self.gameState.communityCards
                    )
                }

                self.playActionSound(decision.action)
                let transition = self.engine.apply(action: decision.action, by: seatIndex)
                self.gameState = self.engine.state
                self.handleTransition(transition)
            }
        }
    }

    private func scheduleRunoutStep() {
        botLoopTask?.cancel()
        let token = sessionToken
        let handNo = gameState.handNumber
        botLoopTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 620_000_000)
            guard let self,
                  !Task.isCancelled,
                  self.sessionToken == token,
                  self.gameState.handNumber == handNo else { return }

            let transition = self.engine.stepRunoutStreet()
            self.gameState = self.engine.state
            SoundManager.shared.play(.deal, enabled: self.config.soundEnabled)
            self.handleTransition(transition)
        }
    }

    private func handleTransition(_ transition: HandTransition) {
        switch transition {
        case .nextActor:
            driveNextTurn()
        case .streetAdvanced:
            SoundManager.shared.play(.deal, enabled: config.soundEnabled)
            if gameState.isRunoutPending {
                scheduleRunoutStep()
            } else {
                driveNextTurn()
            }
        case .runoutRequired:
            scheduleRunoutStep()
        case .handFinished:
            finalizeFinishedHand()
        }
    }

    private func finalizeFinishedHand() {
        currentAdvice = nil
        isAnalyzingCoach = false
        let hero = gameState.hero
        let heroEndChips = hero?.chips ?? heroStartingChipsThisHand
        let heroNet = heroEndChips - heroStartingChipsThisHand

        if heroNet > 0 {
            SoundManager.shared.play(.win, enabled: config.soundEnabled)
        }

        // Update persistent stats
        stats.totalHands += 1
        stats.heroNetChips += heroNet
        if let hHud = hero?.hud {
            stats.heroHUD = hHud
        }
        stats.bankrollHistory.append(
            BankrollPoint(handNumber: stats.totalHands, cumulativeNetChips: stats.heroNetChips)
        )

        // Build revealed hands if showdown or reveal enabled
        let revealed: [RevealedPlayerHand] = gameState.players.compactMap { p in
            guard !p.isSittingOut, !p.isFolded, !p.isHero, p.holeCards.count == 2 else { return nil }
            guard p.revealedAtShowdown || config.revealBotCardsAtEnd else { return nil }
            let desc: String
            if gameState.communityCards.count >= 3 {
                desc = HandEvaluator.evaluate(p.holeCards + gameState.communityCards).vietnameseDescription
            } else {
                desc = CanonicalHand(cards: p.holeCards).code
            }
            return RevealedPlayerHand(
                seatIndex: p.seatIndex,
                playerName: p.name,
                position: p.position,
                archetype: p.archetype,
                holeCards: p.holeCards,
                handDescription: desc
            )
        }

        let totalPotInHand = gameState.players.reduce(0) { $0 + $1.totalHandContribution }
        let record = HandRecord(
            handNumber: gameState.handNumber,
            tableSize: gameState.tableSize,
            heroPosition: hero?.position ?? .utg,
            heroCards: hero?.holeCards ?? [],
            communityCards: gameState.communityCards,
            totalPotChips: totalPotInHand,
            heroNetChips: heroNet,
            winners: gameState.winners,
            revealedHands: revealed,
            actionLog: gameState.actionLog,
            heroGrades: currentHandHeroGrades,
            summaryInsight: gameState.handSummaryInsight
        )
        handHistory.insert(record, at: 0)
        if handHistory.count > 200 {
            handHistory = Array(handHistory.prefix(200))
        }

        store.saveStats(stats)
        store.saveHandHistory(handHistory)

        if config.autoDealNextHand && (hero?.chips ?? 0) >= PokerCurrency.bigBlind {
            let token = sessionToken
            let handNo = gameState.handNumber
            botLoopTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: 1_800_000_000)
                guard let self,
                      !Task.isCancelled,
                      self.sessionToken == token,
                      self.gameState.handNumber == handNo,
                      self.gameState.isHandFinished else { return }
                self.startNewHand()
            }
        }
    }

    private func playActionSound(_ action: PlayerAction) {
        switch action {
        case .fold: SoundManager.shared.play(.fold, enabled: config.soundEnabled)
        case .check: SoundManager.shared.play(.check, enabled: config.soundEnabled)
        case .call, .bet, .raise, .allIn: SoundManager.shared.play(.chip, enabled: config.soundEnabled)
        }
    }

    private func cancelBackgroundWork() {
        botLoopTask?.cancel()
        coachTask?.cancel()
        geminiDeepTask?.cancel()
        botLoopTask = nil
        coachTask = nil
        geminiDeepTask = nil
        isLoadingGeminiDeepInsight = false
    }
}
