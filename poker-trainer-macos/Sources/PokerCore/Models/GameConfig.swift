import Foundation

public enum DrillMode: String, CaseIterable, Codable, Sendable, Identifiable {
    case standardCash = "Cash Game Chuẩn"
    case preflopFullRing = "Luyện Preflop 8-10 Người"
    case facing3Bet = "Đối Mặt 3-Bet"
    case cbetSpot = "Luyện C-Bet & Flop"
    case multiwayPot = "Pot Nhiều Nhà (Multiway)"
    case shortStack = "Short Stack (20-35 BB)"

    public var id: String { rawValue }

    public var vietnameseDescription: String {
        switch self {
        case .standardCash:
            "Chơi cash game tự nhiên bàn 8-10 người, blind $5/$10, buy-in 1,000 chip (20k)."
        case .preflopFullRing:
            "Tăng tỷ lệ bài đáng chơi ở đầu/giữa/cuối bàn để rèn kỹ năng open, call, 3-bet full-ring."
        case .facing3Bet:
            "Thường xuyên đưa vào tình huống bạn open hoặc nhận 3-bet để luyện phản ứng 4-bet/call/fold."
        case .cbetSpot:
            "Hero thường ở vị trí có bài playable để thực hành đọc mặt Flop, C-bet & check-raise."
        case .multiwayPot:
            "Tạo kịch bản bàn đông người theo vào Flop (3-5 nhà), luyện kỷ luật multiway."
        case .shortStack:
            "Luyện stack ngắn 20-35 BB ($200-$350 = 4k-7k) với chiến thuật push/fold & 3-bet jam."
        }
    }
}

public enum BotSpeed: String, CaseIterable, Codable, Sendable, Identifiable {
    case slow = "Chậm"
    case normal = "Vừa"
    case fast = "Nhanh"
    case instant = "Tức thì"

    public var id: String { rawValue }

    public var delaySeconds: Double {
        switch self {
        case .slow: 0.90
        case .normal: 0.45
        case .fast: 0.20
        case .instant: 0.04
        }
    }
}

public enum CoachDisplayMode: String, CaseIterable, Codable, Sendable, Identifiable {
    case guidedLive = "Hướng dẫn từng bước"
    case examMode = "Thi đấu (Chấm sau)"

    public var id: String { rawValue }

    public var shortDescription: String {
        switch self {
        case .guidedLive: "Hiển thị phân tích AI 5 bước trước khi bạn ra quyết định."
        case .examMode: "Ẩn gợi ý trước khi đánh để bạn tự suy nghĩ, sau đó AI chấm điểm & giải thích."
        }
    }
}

public enum LLMProvider: String, CaseIterable, Codable, Sendable, Identifiable {
    case orcaGeminiCLI = "Orca Gemini (agy CLI)"
    case openAICompatible = "OpenAI / Custom"
    case ollama = "Ollama (Local)"
    case gemini = "Gemini API"

    public var id: String { rawValue }

    public var defaultEndpoint: String {
        switch self {
        case .orcaGeminiCLI: "~/.local/bin/agy"
        case .openAICompatible: "https://api.openai.com/v1/chat/completions"
        case .ollama: "http://localhost:11434/api/chat"
        case .gemini: "https://generativelanguage.googleapis.com/v1beta/models"
        }
    }

    public var defaultModel: String {
        switch self {
        case .orcaGeminiCLI: "gemini-4-neon-high"
        case .openAICompatible: "gpt-4o-mini"
        case .ollama: "qwen2.5:14b"
        case .gemini: "gemini-2.5-flash"
        }
    }

    public static let orcaRecommendedModels: [(id: String, label: String)] = [
        ("gemini-4-neon-high", "Gemini 4 Neon (High) — Đang dùng trong Orca"),
        ("gemini-4-neon-medium", "Gemini 4 Neon (Medium)"),
        ("gemini-4-neon-low", "Gemini 4 Neon (Low — Nhanh)"),
        ("gemini-3.8-flash-low", "Gemini 3.8 Flash (Low — Siêu nhanh)")
    ]
}

public struct LLMConfig: Codable, Sendable, Equatable {
    public var enabled: Bool = true
    public var provider: LLMProvider = .orcaGeminiCLI
    public var endpointURL: String = "~/.local/bin/agy"
    public var apiKey: String = ""
    public var modelName: String = "gemini-4-neon-high"
    public var autoDeepAnalyzeOnHeroTurn: Bool = false

    public init() {}

    public init(
        enabled: Bool = true,
        provider: LLMProvider = .orcaGeminiCLI,
        endpointURL: String = "~/.local/bin/agy",
        apiKey: String = "",
        modelName: String = "gemini-4-neon-high",
        autoDeepAnalyzeOnHeroTurn: Bool = false
    ) {
        self.enabled = enabled
        self.provider = provider
        self.endpointURL = endpointURL
        self.apiKey = apiKey
        self.modelName = modelName
        self.autoDeepAnalyzeOnHeroTurn = autoDeepAnalyzeOnHeroTurn
    }

    private enum CodingKeys: String, CodingKey {
        case enabled, provider, endpointURL, apiKey, modelName, autoDeepAnalyzeOnHeroTurn
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.enabled = try container.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        self.provider = try container.decodeIfPresent(LLMProvider.self, forKey: .provider) ?? .orcaGeminiCLI
        self.endpointURL = try container.decodeIfPresent(String.self, forKey: .endpointURL) ?? self.provider.defaultEndpoint
        self.apiKey = try container.decodeIfPresent(String.self, forKey: .apiKey) ?? ""
        self.modelName = try container.decodeIfPresent(String.self, forKey: .modelName) ?? self.provider.defaultModel
        self.autoDeepAnalyzeOnHeroTurn = try container.decodeIfPresent(Bool.self, forKey: .autoDeepAnalyzeOnHeroTurn) ?? false
    }
}

public struct GameConfig: Codable, Sendable, Equatable {
    public var tableSize: TableSize = .nine
    public var drillMode: DrillMode = .standardCash
    public var botSpeed: BotSpeed = .normal
    public var coachMode: CoachDisplayMode = .guidedLive
    public var fourColorDeck: Bool = true
    public var showBotArchetypes: Bool = true
    public var showBotHUD: Bool = true
    public var autoRebuyBots: Bool = true
    public var autoDealNextHand: Bool = false
    public var soundEnabled: Bool = true
    public var revealBotCardsAtEnd: Bool = true
    public var llmConfig: LLMConfig = LLMConfig()

    public init() {}
}
