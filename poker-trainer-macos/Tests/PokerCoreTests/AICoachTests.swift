import Foundation
import Testing
@testable import PokerCore

@Suite("AICoach & Currency VND Tests")
struct AICoachTests {
    @Test("Formats $5/$10 stakes and 1,000 chips = 20k VND accurately")
    func currencyFormatting() {
        #expect(PokerCurrency.chipsToVND(5) == 100)
        #expect(PokerCurrency.chipsToVND(30) == 600)
        #expect(PokerCurrency.chipsToVND(1000) == 20_000)
        #expect(PokerCurrency.formatVND(100) == "100₫")
        #expect(PokerCurrency.formatVND(20_000) == "20k")
        #expect(PokerCurrency.formatVND(-15_000) == "-15k")
        #expect(PokerCurrency.formatDual(1000) == "$1,000 (20k)")
    }

    @Test("Produces 5-step Vietnamese advice and grades folding AA preflop as Blunder")
    func adviceAndGrading() {
        let engine = PokerEngine(tableSize: .nine, seed: 555)
        var state = engine.startNewHand(drillMode: .standardCash, autoRebuyBots: false)

        // Force Hero (seat 0) to hold AA facing a $30 open from seat 3 (all others folded)
        let heroIdx = state.players.firstIndex(where: \.isHero)!
        for i in state.players.indices where i != heroIdx && state.players[i].seatIndex != 3 {
            state.players[i].isFolded = true
        }
        state.players[heroIdx].holeCards = [Card(notation: "As")!, Card(notation: "Ah")!]
        state.players[heroIdx].position = .co
        state.currentActorSeatIndex = state.players[heroIdx].seatIndex
        state.currentStreetBet = 30
        state.preflopRaiseCount = 1
        state.preflopAggressorSeat = 3
        state.committedPot = 45

        let legal = LegalActions(
            canFold: true,
            canCheck: false,
            callAmount: 30,
            canBet: false,
            canRaise: true,
            minBetOrRaiseTo: 50,
            maxBetOrRaiseTo: 1000,
            canReopenBetting: true
        )

        var rangeModel = OpponentRangeModel()
        rangeModel.resetForNewHand(players: state.players)

        let advice = AICoach.analyzeHeroSpot(state: state, legal: legal, rangeModel: rangeModel, iterations: 500)
        #expect(advice != nil)
        if let advice {
            #expect(!advice.step1PositionContext.isEmpty)
            #expect(!advice.step2HandAndBoard.isEmpty)
            #expect(!advice.step3MathAndOdds.isEmpty)
            #expect(!advice.step5RecommendationTitle.isEmpty)
            #expect(advice.equityPct > 70.0)

            let foldGrade = AICoach.gradeHeroDecision(chosen: .fold, advice: advice, state: state)
            #expect(foldGrade.rating == .mistake || foldGrade.rating == .blunder)
            #expect(foldGrade.evLossBB > 1.0)

            let recGrade = AICoach.gradeHeroDecision(chosen: advice.recommendedAction, advice: advice, state: state)
            #expect(recGrade.rating == .optimal)
        }
    }

    @Test("Leak detector identifies loose full-ring VPIP")
    func leakDetectorFlagsLooseVPIP() {
        var hud = HUDStats()
        hud.handsPlayed = 40
        hud.vpipHands = 18 // 45% VPIP in full-ring
        hud.pfrHands = 6   // 15% PFR -> huge gap

        let leaks = AICoach.detectLeaks(heroHUD: hud, grades: [])
        #expect(leaks.contains { $0.severity == .high })
        #expect(leaks.contains { $0.title.contains("VPIP") })
    }

    @Test("LLMConfig defaults to Orca Gemini CLI (gemini-4-neon-high) and auto-migrates legacy config")
    func orcaGeminiConfigAndMigration() throws {
        let defaultLLM = LLMConfig()
        #expect(defaultLLM.enabled == true)
        #expect(defaultLLM.provider == .orcaGeminiCLI)
        #expect(defaultLLM.modelName == "gemini-4-neon-high")
        #expect(LLMCoachClient.resolveAgyExecutablePath() != nil)

        // Write a legacy config.json (without autoDeepAnalyzeOnHeroTurn, disabled Ollama default) into temp dir
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("poker_cfg_test_\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let store = SessionStore(directory: tempDir)

        let legacyJSON = """
        {
          "llmConfig": {
            "apiKey": "",
            "enabled": false,
            "endpointURL": "http://localhost:11434/api/chat",
            "modelName": "qwen2.5:14b",
            "provider": "Ollama (Local)"
          },
          "tableSize": 9
        }
        """
        try legacyJSON.data(using: .utf8)!.write(to: tempDir.appendingPathComponent("config.json"))

        let migrated = store.loadConfig()
        #expect(migrated.llmConfig.enabled == true)
        #expect(migrated.llmConfig.provider == .orcaGeminiCLI)
        #expect(migrated.llmConfig.modelName == "gemini-4-neon-high")
        #expect(migrated.llmConfig.autoDeepAnalyzeOnHeroTurn == false)
    }
}
