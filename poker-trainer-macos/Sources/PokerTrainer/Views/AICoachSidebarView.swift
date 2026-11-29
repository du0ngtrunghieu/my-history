import SwiftUI
import PokerCore

struct AICoachSidebarView: View {
    @ObservedObject var vm: TableViewModel
    @State private var chatInput: String = ""

    var body: some View {
        VStack(spacing: 0) {
            // Segmented Top Tabs
            HStack(spacing: 4) {
                ForEach(SidebarTab.allCases) { tab in
                    Button {
                        vm.selectedSidebarTab = tab
                    } label: {
                        VStack(spacing: 2) {
                            Image(systemName: tab.iconName)
                                .font(.system(size: 12))
                            Text(tab.rawValue)
                                .font(.system(size: 10, weight: .bold))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(vm.selectedSidebarTab == tab ? CasinoTheme.gold.opacity(0.20) : Color.clear)
                        .foregroundStyle(vm.selectedSidebarTab == tab ? CasinoTheme.gold : CasinoTheme.textSecondary)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(8)
            .background(CasinoTheme.surface)

            Divider().background(Color.white.opacity(0.10))

            // Active tab content
            Group {
                switch vm.selectedSidebarTab {
                case .coach:
                    coachTabView
                case .range:
                    RangeChartView(vm: vm)
                case .history:
                    HandHistoryView(vm: vm)
                case .ledger:
                    SessionLedgerView(vm: vm)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(CasinoTheme.surface.opacity(0.98))
        .overlay(alignment: .leading) {
            Divider().background(Color.white.opacity(0.12))
        }
    }

    private var coachTabView: some View {
        VStack(spacing: 0) {
            // Live AI Model status strip
            HStack(spacing: 6) {
                Image(systemName: vm.config.llmConfig.enabled ? "sparkles" : "cpu")
                    .font(.system(size: 10.5))
                    .foregroundStyle(vm.config.llmConfig.enabled ? CasinoTheme.gold : CasinoTheme.textMuted)
                Text(
                    vm.config.llmConfig.enabled
                        ? "Orca AI: \(vm.config.llmConfig.modelName)"
                        : "AI Coach Offline (Local)"
                )
                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(vm.config.llmConfig.enabled ? CasinoTheme.gold : CasinoTheme.textSecondary)
                .lineLimit(1)
                Spacer()
                Button("Đổi model") {
                    vm.showSettingsSheet = true
                }
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(CasinoTheme.infoBlue)
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Color.black.opacity(0.24))

            Divider().background(Color.white.opacity(0.08))

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if vm.isHeroTurn {
                        if vm.config.coachMode == .examMode && !vm.examHintRevealed {
                            examModeMaskCard
                        } else if vm.isAnalyzingCoach && vm.currentAdvice == nil {
                            HStack(spacing: 8) {
                                ProgressView().controlSize(.small).tint(CasinoTheme.gold)
                                Text("AI Coach đang tính Equity & Range 5 bước...")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(CasinoTheme.textSecondary)
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(CasinoTheme.surfaceElevated)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                        } else if let advice = vm.currentAdvice {
                            advice5StepsView(advice)
                        }
                    } else {
                        idleCoachBanner
                    }

                    // Interactive Q&A section
                    qaSectionView
                }
                .padding(12)
            }

            Divider().background(Color.white.opacity(0.10))

            // Quick topic pills + Chat input
            VStack(spacing: 6) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        ForEach(CoachQuickTopic.allCases) { topic in
                            Button(topic.rawValue) {
                                vm.askQuickTopic(topic)
                            }
                            .font(.system(size: 10.5, weight: .semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(CasinoTheme.surfaceElevated)
                            .foregroundStyle(CasinoTheme.gold)
                            .clipShape(Capsule())
                            .buttonStyle(.plain)
                        }
                    }
                }

                HStack(spacing: 6) {
                    TextField("Hỏi AI Coach về ván này...", text: $chatInput)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(Color.black.opacity(0.32))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                        .onSubmit {
                            sendChat()
                        }

                    Button {
                        sendChat()
                    } label: {
                        Image(systemName: "paperplane.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(.black)
                            .padding(8)
                            .background(CasinoTheme.gold)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                    .buttonStyle(.plain)
                    .disabled(chatInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || vm.isAskingLLM)
                }
            }
            .padding(10)
            .background(CasinoTheme.surface)
        }
    }

    private func sendChat() {
        let text = chatInput
        chatInput = ""
        vm.askQuestion(text)
    }

    private var examModeMaskCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "graduationcap.fill")
                    .foregroundStyle(CasinoTheme.gold)
                Text("Chế độ Thi Đấu đang bật")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(CasinoTheme.gold)
            }
            Text("Hãy tự phân tích vị trí, Pot Odds và Range đối thủ để ra quyết định. AI Coach sẽ chấm điểm EV ngay sau khi bạn chọn hành động.")
                .font(.system(size: 11.5))
                .foregroundStyle(CasinoTheme.textSecondary)
            Button("Mở gợi ý 5 bước ngay") {
                vm.examHintRevealed = true
            }
            .buttonStyle(.borderedProminent)
            .tint(CasinoTheme.gold)
            .controlSize(.small)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(CasinoTheme.surfaceElevated)
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private var idleCoachBanner: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: "brain.head.profile")
                    .foregroundStyle(CasinoTheme.gold)
                Text(vm.gameState.isHandFinished ? "Ván bài đã kết thúc" : "Đang quan sát đối thủ...")
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundStyle(.white)
            }
            if vm.gameState.isHandFinished {
                Text(vm.gameState.handSummaryInsight)
                    .font(.system(size: 11.5))
                    .foregroundStyle(CasinoTheme.emerald)
            } else {
                Text("Khi tới lượt bạn, AI Coach sẽ hiển thị hướng dẫn 5 bước chi tiết kèm EV (BB & VND).")
                    .font(.system(size: 11.5))
                    .foregroundStyle(CasinoTheme.textSecondary)
            }
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(CasinoTheme.surfaceElevated)
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    @ViewBuilder
    private func advice5StepsView(_ advice: CoachAdvice) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            // Top Recommendation Hero Card (Step 5 highlighted at top too for instant scan, plus numbered steps)
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(advice.spotTitle)
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(CasinoTheme.gold)
                    Spacer()
                    Text(advice.frequencyMix)
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(CasinoTheme.emerald)
                }

                Text("Khuyến nghị: \(advice.step5RecommendationTitle)")
                    .font(.system(size: 13.5, weight: .heavy))
                    .foregroundStyle(.white)

                Text(advice.step5RecommendationBody)
                    .font(.system(size: 11.5))
                    .foregroundStyle(CasinoTheme.textSecondary)
            }
            .padding(10)
            .background(
                LinearGradient(
                    colors: [CasinoTheme.gold.opacity(0.18), CasinoTheme.surfaceElevated],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(CasinoTheme.gold.opacity(0.45), lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 10))

            // Steps 1-4
            stepCard(num: "1", title: "Vị trí & Bối cảnh bàn", body: advice.step1PositionContext, accent: CasinoTheme.infoBlue)
            stepCard(num: "2", title: "Bài của bạn & Mặt Flop/Board", body: advice.step2HandAndBoard, accent: CasinoTheme.emerald)
            stepCard(num: "3", title: "Toán học: Equity, Pot Odds & Implied Odds", body: advice.step3MathAndOdds, accent: CasinoTheme.gold)
            stepCard(num: "4", title: "Đọc đối thủ & Khai thác", body: advice.step4OpponentReads, accent: Color(red: 0.72, green: 0.44, blue: 0.94))

            // EV Table
            VStack(alignment: .leading, spacing: 5) {
                Text("5. So sánh EV các lựa chọn (BB & VND)")
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundStyle(CasinoTheme.gold)

                ForEach(advice.evOptions) { opt in
                    HStack {
                        HStack(spacing: 4) {
                            if opt.isRecommended {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 11))
                                    .foregroundStyle(CasinoTheme.emerald)
                            }
                            Text(opt.label)
                                .font(.system(size: 11, weight: opt.isRecommended ? .bold : .medium))
                                .foregroundStyle(.white)
                        }
                        Spacer()
                        Text("\(PokerCurrency.formatBBValue(opt.evBB, signed: true)) (\(PokerCurrency.formatVND(opt.evVND, signed: true)))")
                            .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(opt.evChips >= 0 ? CasinoTheme.emerald : CasinoTheme.danger)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(opt.isRecommended ? CasinoTheme.emerald.opacity(0.14) : Color.black.opacity(0.22))
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                }
            }
            .padding(9)
            .background(CasinoTheme.surfaceElevated)
            .clipShape(RoundedRectangle(cornerRadius: 10))

            // Gemini 4 Neon Deep Analysis Card
            if vm.config.llmConfig.enabled {
                geminiDeepAnalysisCard
            }
        }
    }

    @ViewBuilder
    private var geminiDeepAnalysisCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles")
                    .font(.system(size: 11))
                    .foregroundStyle(CasinoTheme.gold)
                Text("Phân tích sâu (\(vm.config.llmConfig.modelName))")
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundStyle(CasinoTheme.gold)
                Spacer()
                if vm.isLoadingGeminiDeepInsight {
                    ProgressView().controlSize(.mini).tint(CasinoTheme.gold)
                } else {
                    Button(vm.geminiDeepInsight == nil ? "Hỏi Gemini ngay" : "Phân tích lại") {
                        vm.requestGeminiDeepAnalysis()
                    }
                    .font(.system(size: 10.5, weight: .bold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(CasinoTheme.gold.opacity(0.22))
                    .foregroundStyle(CasinoTheme.gold)
                    .clipShape(Capsule())
                    .buttonStyle(.plain)
                }
            }

            if let insight = vm.geminiDeepInsight {
                Text(LocalizedStringKey(insight))
                    .font(.system(size: 11))
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
            } else if vm.isLoadingGeminiDeepInsight {
                Text("Đang gửi thế bài tới \(vm.config.llmConfig.modelName)...")
                    .font(.system(size: 11))
                    .foregroundStyle(CasinoTheme.textSecondary)
            } else {
                Text("Bấm \"Hỏi Gemini ngay\" để \(vm.config.llmConfig.modelName) phân tích bẫy & kế hoạch các street sau.")
                    .font(.system(size: 10.5))
                    .foregroundStyle(CasinoTheme.textSecondary)
            }
        }
        .padding(9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(CasinoTheme.gold.opacity(0.08))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(CasinoTheme.gold.opacity(0.32), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private func stepCard(num: String, title: String, body: String, accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text("BƯỚC \(num)")
                    .font(.system(size: 9.5, weight: .black))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(accent.opacity(0.22))
                    .foregroundStyle(accent)
                    .clipShape(Capsule())
                Text(title)
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundStyle(.white)
            }
            Text(body)
                .font(.system(size: 11))
                .foregroundStyle(CasinoTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(CasinoTheme.surfaceElevated.opacity(0.88))
        .clipShape(RoundedRectangle(cornerRadius: 9))
    }

    private var qaSectionView: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Hỏi đáp AI Coach")
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundStyle(CasinoTheme.gold)
                if vm.isAskingLLM {
                    ProgressView().controlSize(.mini).tint(CasinoTheme.gold)
                }
            }

            ForEach(vm.qaMessages) { msg in
                HStack {
                    if msg.isUser { Spacer(minLength: 24) }
                    Text(LocalizedStringKey(msg.text))
                        .font(.system(size: 11))
                        .foregroundStyle(msg.isUser ? .black : .white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(msg.isUser ? CasinoTheme.gold : CasinoTheme.surfaceElevated)
                        .clipShape(RoundedRectangle(cornerRadius: 9))
                    if !msg.isUser { Spacer(minLength: 12) }
                }
            }
        }
        .padding(.top, 4)
    }
}
