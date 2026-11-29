import SwiftUI
import PokerCore

struct ActionBarView: View {
    @ObservedObject var vm: TableViewModel

    var body: some View {
        VStack(spacing: 8) {
            // Last Decision Grade Toast
            if let grade = vm.lastDecisionGrade {
                HStack(spacing: 8) {
                    Text(grade.rating.badgeText)
                        .font(.system(size: 11, weight: .heavy))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(CasinoTheme.gradeColor(grade.rating))
                        .foregroundStyle(.black)
                        .clipShape(Capsule())

                    Text(grade.feedbackVietnamese)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(CasinoTheme.textPrimary)
                        .lineLimit(2)

                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(CasinoTheme.gradeColor(grade.rating).opacity(0.14))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(CasinoTheme.gradeColor(grade.rating).opacity(0.45), lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            if vm.gameState.isHandFinished {
                finishedHandBar
            } else if vm.isHeroTurn {
                heroBettingBar
            } else {
                waitingForBotsBar
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(CasinoTheme.surface)
        .overlay(alignment: .top) {
            Divider().background(Color.white.opacity(0.10))
        }
    }

    private var finishedHandBar: some View {
        let heroChips = vm.gameState.hero?.chips ?? 0
        let needsRebuy = heroChips < PokerCurrency.bigBlind

        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Ván #\(vm.gameState.handNumber) đã kết thúc")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(CasinoTheme.gold)
                Text(vm.gameState.handSummaryInsight)
                    .font(.system(size: 12))
                    .foregroundStyle(CasinoTheme.textSecondary)
            }

            Spacer()

            if heroChips < PokerCurrency.buyInChips && !needsRebuy {
                Button {
                    vm.topUpHero()
                } label: {
                    Label("Nạp đủ $1,000 (20k)", systemImage: "plus.circle")
                        .font(.system(size: 12, weight: .semibold))
                }
                .buttonStyle(.bordered)
            }

            if needsRebuy {
                Button {
                    vm.rebuyHero()
                } label: {
                    Label("Rebuy +$1,000 (+20k) [Space]", systemImage: "banknote.fill")
                        .font(.system(size: 13, weight: .bold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.borderedProminent)
                .tint(CasinoTheme.gold)
            } else {
                Button {
                    vm.startNewHand()
                } label: {
                    Label("Ván tiếp theo [Space]", systemImage: "play.fill")
                        .font(.system(size: 13, weight: .bold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.borderedProminent)
                .tint(CasinoTheme.emerald)
            }
        }
    }

    private var waitingForBotsBar: some View {
        let actorName = vm.gameState.currentActorSeatIndex
            .flatMap { vm.gameState.player(at: $0)?.name } ?? "Đang chia bài..."
        return HStack {
            ProgressView()
                .controlSize(.small)
                .tint(CasinoTheme.gold)
            Text(vm.gameState.isRunoutPending ? "Đang lật các lá bài chung..." : "Lượt của \(actorName)...")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(CasinoTheme.textSecondary)
            Spacer()
            if let advice = vm.currentAdvice {
                Text("Khuyến nghị: \(advice.step5RecommendationTitle)")
                    .font(.system(size: 12))
                    .foregroundStyle(CasinoTheme.gold)
            }
        }
        .padding(.vertical, 6)
    }

    private var heroBettingBar: some View {
        let legal = vm.heroLegalActions
        let betTarget = Int(vm.raiseSliderValue.rounded())

        return VStack(spacing: 8) {
            // Quick bet sizing row
            if legal.canIncreaseBet {
                HStack(spacing: 6) {
                    Text("Chọn mức \(legal.canBet ? "Bet" : "Raise"):")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(CasinoTheme.textSecondary)

                    ForEach(quickBetPresets(legal: legal), id: \.label) { preset in
                        Button(preset.label) {
                            vm.raiseSliderValue = Double(preset.amount)
                        }
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            abs(betTarget - preset.amount) <= 2
                                ? CasinoTheme.gold.opacity(0.28)
                                : CasinoTheme.surfaceElevated
                        )
                        .foregroundStyle(CasinoTheme.gold)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                        .buttonStyle(.plain)
                    }

                    if legal.maxBetOrRaiseTo > legal.minBetOrRaiseTo {
                        Slider(
                            value: $vm.raiseSliderValue,
                            in: Double(legal.minBetOrRaiseTo)...Double(legal.maxBetOrRaiseTo),
                            step: 5
                        )
                        .tint(CasinoTheme.gold)
                    } else {
                        Spacer()
                    }

                    Text("\(PokerCurrency.formatDual(betTarget))")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white)
                        .frame(minWidth: 115, alignment: .trailing)
                }
            }

            // Primary action buttons
            HStack(spacing: 10) {
                if legal.canFold {
                    actionButton(
                        title: "Fold [F]",
                        subtitle: "Bỏ bài",
                        color: Color(red: 0.45, green: 0.22, blue: 0.24)
                    ) {
                        vm.performHeroAction(.fold)
                    }
                }

                if legal.canCheck {
                    actionButton(
                        title: "Check [C]",
                        subtitle: "$0",
                        color: CasinoTheme.infoBlue.opacity(0.85)
                    ) {
                        vm.performHeroAction(.check)
                    }
                } else if legal.callAmount > 0 {
                    actionButton(
                        title: "Call [C]",
                        subtitle: PokerCurrency.formatDual(legal.callAmount),
                        color: CasinoTheme.emerald.opacity(0.90)
                    ) {
                        vm.performHeroAction(.call)
                    }
                }

                if legal.canIncreaseBet {
                    let isAllInAmount = betTarget >= legal.maxBetOrRaiseTo
                    let label = isAllInAmount
                        ? "All-in [R]"
                        : (legal.canBet ? "Bet [R]" : "Raise [R]")
                    actionButton(
                        title: label,
                        subtitle: PokerCurrency.formatDual(betTarget),
                        color: isAllInAmount ? CasinoTheme.danger : Color(red: 0.86, green: 0.56, blue: 0.14)
                    ) {
                        if legal.canBet {
                            vm.performHeroAction(.bet(betTarget))
                        } else {
                            vm.performHeroAction(.raise(to: betTarget))
                        }
                    }

                    if !isAllInAmount {
                        actionButton(
                            title: "All-in [A]",
                            subtitle: PokerCurrency.formatDual(legal.maxBetOrRaiseTo),
                            color: CasinoTheme.danger.opacity(0.92)
                        ) {
                            vm.performHeroAction(.allIn)
                        }
                    }
                }

                Spacer(minLength: 0)

                // One-click apply AI Coach recommendation
                if let advice = vm.currentAdvice, vm.config.coachMode == .guidedLive || vm.examHintRevealed {
                    Button {
                        vm.performHeroAction(advice.recommendedAction)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "sparkles")
                            VStack(alignment: .leading, spacing: 1) {
                                Text("Làm theo AI")
                                    .font(.system(size: 11, weight: .bold))
                                Text(advice.recommendedAction.shortLabel(callAmount: legal.callAmount))
                                    .font(.system(size: 10, design: .monospaced))
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(CasinoTheme.gold.opacity(0.18))
                        .foregroundStyle(CasinoTheme.gold)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .strokeBorder(CasinoTheme.gold.opacity(0.65), lineWidth: 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func actionButton(title: String, subtitle: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 1) {
                Text(title)
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                Text(subtitle)
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .opacity(0.92)
            }
            .foregroundStyle(.white)
            .frame(minWidth: 108)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(color)
            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            .shadow(color: .black.opacity(0.3), radius: 3, y: 1)
        }
        .buttonStyle(.plain)
    }

    private func quickBetPresets(legal: LegalActions) -> [(label: String, amount: Int)] {
        let minVal = legal.minBetOrRaiseTo
        let maxVal = legal.maxBetOrRaiseTo
        let pot = max(10, vm.gameState.totalPot)
        let bb = vm.gameState.bigBlind

        func clamp5(_ raw: Int) -> Int {
            let r = max(5, ((raw + 2) / 5) * 5)
            return min(max(r, minVal), maxVal)
        }

        var items: [(String, Int)]
        if vm.gameState.street == .preflop && vm.gameState.preflopRaiseCount == 0 {
            items = [
                ("2.5x", clamp5(Int(Double(bb) * 2.5))),
                ("3x", clamp5(bb * 3)),
                ("4x", clamp5(bb * 4)),
                ("Pot", clamp5(pot + vm.gameState.currentStreetBet)),
                ("All-in", maxVal)
            ]
        } else {
            let base = vm.gameState.currentStreetBet
            items = [
                ("1/3 Pot", clamp5(base + pot / 3)),
                ("1/2 Pot", clamp5(base + pot / 2)),
                ("2/3 Pot", clamp5(base + (pot * 2) / 3)),
                ("Pot", clamp5(base + pot)),
                ("All-in", maxVal)
            ]
        }

        // Deduplicate identical amounts while keeping order
        var seen: Set<Int> = []
        return items.filter { seen.insert($0.1).inserted }
    }
}
