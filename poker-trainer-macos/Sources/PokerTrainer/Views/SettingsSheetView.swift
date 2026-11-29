import SwiftUI
import PokerCore

struct SettingsSheetView: View {
    @ObservedObject var vm: TableViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var draftConfig: GameConfig = GameConfig()
    @State private var testStatusMessage: String?
    @State private var isTestingLLM: Bool = false
    @State private var availableOrcaModels: [(id: String, label: String)] = LLMProvider.orcaRecommendedModels
    @State private var isLoadingOrcaModels: Bool = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Cài Đặt Bàn Tập & AI Coach")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(CasinoTheme.gold)
                Spacer()
                Button("Đóng") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding()
            .background(CasinoTheme.surface)

            Divider()

            Form {
                Section("Thông số bàn ($5/$10 · 1 Buy-in = 1,000 chip = 20k)") {
                    Picker("Số người trên bàn", selection: $draftConfig.tableSize) {
                        ForEach(TableSize.allCases) { size in
                            Text(size.displayName).tag(size)
                        }
                    }
                    .pickerStyle(.segmented)

                    Picker("Chế độ luyện tập", selection: $draftConfig.drillMode) {
                        ForEach(DrillMode.allCases) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }

                    Text(draftConfig.drillMode.vietnameseDescription)
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Picker("Tốc độ Bot", selection: $draftConfig.botSpeed) {
                        ForEach(BotSpeed.allCases) { speed in
                            Text(speed.rawValue).tag(speed)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section("Trợ Lý AI & Giao Diện") {
                    Picker("Chế độ AI Coach", selection: $draftConfig.coachMode) {
                        ForEach(CoachDisplayMode.allCases) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }
                    Text(draftConfig.coachMode.shortDescription)
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Toggle("Bộ bài 4 màu (♠ Đen · ♥ Đỏ · ♦ Xanh dương · ♣ Xanh lá)", isOn: $draftConfig.fourColorDeck)
                    Toggle("Hiện tính cách Bot (Shark, TAG, LAG, Station, Nit, Trap)", isOn: $draftConfig.showBotArchetypes)
                    Toggle("Hiện chỉ số HUD (VPIP / PFR) của Bot", isOn: $draftConfig.showBotHUD)
                    Toggle("Lật bài Bot còn lại khi kết thúc ván", isOn: $draftConfig.revealBotCardsAtEnd)
                    Toggle("Tự động Rebuy cho Bot khi gần hết chip", isOn: $draftConfig.autoRebuyBots)
                    Toggle("Tự động chia ván tiếp theo", isOn: $draftConfig.autoDealNextHand)
                    Toggle("Âm thanh chia bài & chip", isOn: $draftConfig.soundEnabled)
                }

                Section("AI Huấn Luyện (Mặc định dùng Orca Gemini via agy CLI)") {
                    Toggle("Bật AI Coach nâng cao (Gemini / Ollama / OpenAI)", isOn: $draftConfig.llmConfig.enabled)

                    if draftConfig.llmConfig.enabled {
                        Picker("Nhà cung cấp", selection: $draftConfig.llmConfig.provider) {
                            ForEach(LLMProvider.allCases) { provider in
                                Text(provider.rawValue).tag(provider)
                            }
                        }
                        .onChange(of: draftConfig.llmConfig.provider) { _, newProvider in
                            draftConfig.llmConfig.endpointURL = newProvider.defaultEndpoint
                            draftConfig.llmConfig.modelName = newProvider.defaultModel
                        }

                        if draftConfig.llmConfig.provider == .orcaGeminiCLI {
                            Picker("Chọn nhanh model Orca", selection: $draftConfig.llmConfig.modelName) {
                                ForEach(availableOrcaModels, id: \.id) { item in
                                    Text(item.label).tag(item.id)
                                }
                                if !availableOrcaModels.contains(where: { $0.id == draftConfig.llmConfig.modelName }) {
                                    Text(draftConfig.llmConfig.modelName).tag(draftConfig.llmConfig.modelName)
                                }
                            }

                            HStack {
                                TextField("Đường dẫn agy CLI", text: $draftConfig.llmConfig.endpointURL)
                                Button("Tải danh sách model") {
                                    loadOrcaModels()
                                }
                                .disabled(isLoadingOrcaModels)
                                if isLoadingOrcaModels {
                                    ProgressView().controlSize(.small)
                                }
                            }

                            TextField("Model ID", text: $draftConfig.llmConfig.modelName)
                        } else {
                            TextField("Endpoint URL", text: $draftConfig.llmConfig.endpointURL)
                            TextField("Model", text: $draftConfig.llmConfig.modelName)
                            if draftConfig.llmConfig.provider != .ollama {
                                SecureField("API Key", text: $draftConfig.llmConfig.apiKey)
                            }
                        }

                        Toggle("Tự động phân tích sâu bằng Gemini mỗi khi tới lượt bạn", isOn: $draftConfig.llmConfig.autoDeepAnalyzeOnHeroTurn)

                        HStack {
                            Button("Kiểm tra kết nối") {
                                testLLMConnection()
                            }
                            .disabled(isTestingLLM)

                            if isTestingLLM {
                                ProgressView().controlSize(.small)
                            }
                            if let msg = testStatusMessage {
                                Text(msg)
                                    .font(.caption)
                                    .foregroundStyle(msg.hasPrefix("Thành công") ? .green : .orange)
                            }
                        }
                    }
                }

                Section("Quản lý phiên chơi") {
                    Button(role: .destructive) {
                        vm.resetSession()
                        dismiss()
                    } label: {
                        Label("Xóa lịch sử & Bắt đầu sổ tiền mới", systemImage: "trash")
                    }
                }
            }
            .formStyle(.grouped)

            Divider()

            HStack {
                Spacer()
                Button("Hủy") { dismiss() }
                Button("Lưu cài đặt") {
                    vm.applyUpdatedConfig(draftConfig)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .tint(CasinoTheme.gold)
                .keyboardShortcut(.defaultAction)
            }
            .padding()
            .background(CasinoTheme.surface)
        }
        .frame(width: 560, height: 640)
        .onAppear {
            draftConfig = vm.config
        }
    }

    private func loadOrcaModels() {
        isLoadingOrcaModels = true
        let path = draftConfig.llmConfig.endpointURL
        Task {
            let models = await LLMCoachClient.listAgyModels(configuredPath: path)
            availableOrcaModels = models
            isLoadingOrcaModels = false
        }
    }

    private func testLLMConnection() {
        isTestingLLM = true
        testStatusMessage = nil
        let cfg = draftConfig.llmConfig
        Task {
            do {
                let res = try await LLMCoachClient.ask(
                    question: "Trả lời ngắn 1 câu: Xin chào, tôi là AI Poker Coach.",
                    handContext: "Test kết nối $5/$10",
                    config: cfg
                )
                testStatusMessage = "Thành công: \(res.prefix(40))..."
            } catch {
                testStatusMessage = "Lỗi: \(error.localizedDescription)"
            }
            isTestingLLM = false
        }
    }
}
