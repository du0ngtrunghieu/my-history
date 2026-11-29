import Foundation

public struct BankrollPoint: Codable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public let handNumber: Int
    public let cumulativeNetChips: Int

    public var cumulativeNetVND: Int {
        PokerCurrency.chipsToVND(cumulativeNetChips)
    }

    public init(id: UUID = UUID(), handNumber: Int, cumulativeNetChips: Int) {
        self.id = id
        self.handNumber = handNumber
        self.cumulativeNetChips = cumulativeNetChips
    }
}

public struct SessionStats: Codable, Sendable, Equatable {
    public var totalHands: Int = 0
    public var heroNetChips: Int = 0
    public var heroBuyIns: Int = 1
    public var bankrollHistory: [BankrollPoint] = [BankrollPoint(handNumber: 0, cumulativeNetChips: 0)]
    public var decisionGrades: [DecisionGrade] = []
    public var heroHUD: HUDStats = HUDStats()

    public init() {}

    public var optimalOrGoodRatePct: Double {
        guard !decisionGrades.isEmpty else { return 0 }
        let goodCount = decisionGrades.filter { $0.rating == .optimal || $0.rating == .good }.count
        return Double(goodCount) / Double(decisionGrades.count) * 100.0
    }

    public var bbPer100: Double {
        guard totalHands > 0 else { return 0 }
        let bb = Double(heroNetChips) / Double(PokerCurrency.bigBlind)
        return (bb / Double(totalHands)) * 100.0
    }
}

/// JSON persistence manager storing config, session stats, and recent hand records in Application Support.
public final class SessionStore: @unchecked Sendable {
    public let baseDirectory: URL

    public init(directory: URL? = nil) {
        if let directory {
            self.baseDirectory = directory
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSTemporaryDirectory())
            self.baseDirectory = appSupport.appendingPathComponent("PokerTrainer", isDirectory: true)
        }
        try? FileManager.default.createDirectory(at: baseDirectory, withIntermediateDirectories: true)
    }

    private var configURL: URL { baseDirectory.appendingPathComponent("config.json") }
    private var statsURL: URL { baseDirectory.appendingPathComponent("session_stats.json") }
    private var historyURL: URL { baseDirectory.appendingPathComponent("hand_history.json") }

    private let encoder: JSONEncoder = {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        enc.dateEncodingStrategy = .iso8601
        return enc
    }()

    private let decoder: JSONDecoder = {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        return dec
    }()

    public func loadConfig() -> GameConfig {
        guard let data = try? Data(contentsOf: configURL),
              var config = try? decoder.decode(GameConfig.self, from: data) else {
            var initial = GameConfig()
            if LLMCoachClient.resolveAgyExecutablePath() == nil {
                initial.llmConfig.enabled = false
            }
            return initial
        }

        // Automatically upgrade untouched legacy disabled Ollama default to Orca Gemini (agy CLI) when available
        if !config.llmConfig.enabled,
           config.llmConfig.provider == .ollama,
           config.llmConfig.modelName == "qwen2.5:14b",
           config.llmConfig.apiKey.isEmpty,
           LLMCoachClient.resolveAgyExecutablePath() != nil {
            config.llmConfig = LLMConfig(
                enabled: true,
                provider: .orcaGeminiCLI,
                endpointURL: LLMProvider.orcaGeminiCLI.defaultEndpoint,
                apiKey: "",
                modelName: LLMProvider.orcaGeminiCLI.defaultModel,
                autoDeepAnalyzeOnHeroTurn: false
            )
            saveConfig(config)
        }

        return config
    }

    public func saveConfig(_ config: GameConfig) {
        guard let data = try? encoder.encode(config) else { return }
        try? data.write(to: configURL, options: .atomic)
    }

    public func loadStats() -> SessionStats {
        guard let data = try? Data(contentsOf: statsURL),
              let stats = try? decoder.decode(SessionStats.self, from: data) else {
            return SessionStats()
        }
        return stats
    }

    public func saveStats(_ stats: SessionStats) {
        var trimmed = stats
        if trimmed.decisionGrades.count > 400 {
            trimmed.decisionGrades = Array(trimmed.decisionGrades.suffix(400))
        }
        if trimmed.bankrollHistory.count > 300 {
            trimmed.bankrollHistory = Array(trimmed.bankrollHistory.suffix(300))
        }
        guard let data = try? encoder.encode(trimmed) else { return }
        try? data.write(to: statsURL, options: .atomic)
    }

    public func loadHandHistory() -> [HandRecord] {
        guard let data = try? Data(contentsOf: historyURL),
              let records = try? decoder.decode([HandRecord].self, from: data) else {
            return []
        }
        return records
    }

    public func saveHandHistory(_ records: [HandRecord]) {
        let capped = Array(records.prefix(200))
        guard let data = try? encoder.encode(capped) else { return }
        try? data.write(to: historyURL, options: .atomic)
    }

    public func clearSessionData() {
        try? FileManager.default.removeItem(at: statsURL)
        try? FileManager.default.removeItem(at: historyURL)
    }
}
