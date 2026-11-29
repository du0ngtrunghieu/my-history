import SwiftUI
import PokerCore

struct HandHistoryView: View {
    @ObservedObject var vm: TableViewModel
    @State private var expandedHandID: UUID?

    var body: some View {
        if vm.handHistory.isEmpty {
            VStack(spacing: 10) {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.system(size: 28))
                    .foregroundStyle(CasinoTheme.textMuted)
                Text("Chưa có ván nào hoàn tất")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(CasinoTheme.textSecondary)
                Text("Sau khi hoàn thành mỗi ván, AI sẽ lưu chi tiết hành động, bài đối thủ và điểm chấm quyết định tại đây.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(CasinoTheme.textMuted)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 20)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(vm.handHistory) { record in
                        handCard(record)
                    }
                }
                .padding(12)
            }
        }
    }

    @ViewBuilder
    private func handCard(_ record: HandRecord) -> some View {
        let isExpanded = (expandedHandID == record.id)
        let netColor: Color = record.heroNetChips > 0
            ? CasinoTheme.emerald
            : (record.heroNetChips < 0 ? CasinoTheme.danger : CasinoTheme.textSecondary)

        VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(.easeInOut(duration: 0.18)) {
                    expandedHandID = isExpanded ? nil : record.id
                }
            } label: {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text("Ván #\(record.handNumber)")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(CasinoTheme.gold)
                            Text(record.heroPosition.shortName)
                                .font(.system(size: 10, weight: .bold))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(CasinoTheme.surfaceElevated)
                                .foregroundStyle(.white)
                                .clipShape(Capsule())
                            Text(record.heroCards.map(\.shortName).joined(separator: " "))
                                .font(.system(size: 12, weight: .bold, design: .monospaced))
                                .foregroundStyle(.white)
                        }

                        if !record.communityCards.isEmpty {
                            Text("Board: \(record.communityCards.map(\.shortName).joined(separator: " "))")
                                .font(.system(size: 10.5, design: .monospaced))
                                .foregroundStyle(CasinoTheme.textSecondary)
                        } else {
                            Text("Kết thúc tại Preflop")
                                .font(.system(size: 10.5))
                                .foregroundStyle(CasinoTheme.textMuted)
                        }
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 2) {
                        Text(PokerCurrency.formatDual(record.heroNetChips, signed: true))
                            .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(netColor)
                        if let worst = record.heroGrades.max(by: { $0.evLossBB < $1.evLossBB }) {
                            Text(worst.rating.badgeText)
                                .font(.system(size: 9.5, weight: .bold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1.5)
                                .background(CasinoTheme.gradeColor(worst.rating).opacity(0.22))
                                .foregroundStyle(CasinoTheme.gradeColor(worst.rating))
                                .clipShape(Capsule())
                        }
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isExpanded {
                Divider().background(Color.white.opacity(0.1))

                Text(record.summaryInsight)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(CasinoTheme.gold)

                if !record.heroGrades.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Đánh giá AI Coach:")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.white)
                        ForEach(record.heroGrades) { g in
                            HStack(alignment: .top, spacing: 6) {
                                Text(g.street.shortName)
                                    .font(.system(size: 9.5, weight: .bold))
                                    .foregroundStyle(CasinoTheme.gradeColor(g.rating))
                                Text(g.feedbackVietnamese)
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(CasinoTheme.textSecondary)
                            }
                        }
                    }
                }

                if !record.revealedHands.isEmpty {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Bài đối thủ:")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.white)
                        ForEach(record.revealedHands) { opp in
                            Text("• \(opp.playerName) (\(opp.position.shortName)): \(opp.holeCards.map(\.shortName).joined(separator: " ")) — \(opp.handDescription)")
                                .font(.system(size: 10.5, design: .monospaced))
                                .foregroundStyle(CasinoTheme.textSecondary)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("Diễn biến:")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white)
                    ForEach(record.actionLog) { evt in
                        Text("[\(evt.street.shortName)] \(evt.position.shortName) \(evt.playerName): \(evt.displayText) (Pot $\(evt.potAfter))")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(evt.isHero ? CasinoTheme.gold : CasinoTheme.textMuted)
                    }
                }
            }
        }
        .padding(10)
        .background(CasinoTheme.surfaceElevated.opacity(0.85))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(Color.white.opacity(0.10), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }
}
