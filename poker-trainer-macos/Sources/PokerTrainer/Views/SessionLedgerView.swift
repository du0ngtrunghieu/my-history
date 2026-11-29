import SwiftUI
import PokerCore

struct SessionLedgerView: View {
    @ObservedObject var vm: TableViewModel

    var body: some View {
        let leaks = AICoach.detectLeaks(heroHUD: vm.stats.heroHUD, grades: vm.stats.decisionGrades)

        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // Summary KPI cards
                HStack(spacing: 8) {
                    kpiCard(
                        title: "Lợi nhuận (VND)",
                        value: PokerCurrency.formatVND(PokerCurrency.chipsToVND(vm.heroNetSessionChips), signed: true),
                        sub: PokerCurrency.formatChips(vm.heroNetSessionChips, signed: true),
                        color: vm.heroNetSessionChips >= 0 ? CasinoTheme.emerald : CasinoTheme.danger
                    )
                    kpiCard(
                        title: "Chuẩn AI Coach",
                        value: "\(Int(vm.stats.optimalOrGoodRatePct.rounded()))%",
                        sub: "\(vm.stats.decisionGrades.count) quyết định",
                        color: CasinoTheme.gold
                    )
                    kpiCard(
                        title: "Winrate",
                        value: String(format: "%+.1f", vm.stats.bbPer100),
                        sub: "BB/100 (\(vm.stats.totalHands) ván)",
                        color: CasinoTheme.infoBlue
                    )
                }

                // Bankroll Chart
                VStack(alignment: .leading, spacing: 6) {
                    Text("Biểu đồ Bankroll (VND)")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(CasinoTheme.gold)
                    bankrollChartView(points: vm.stats.bankrollHistory)
                        .frame(height: 110)
                        .padding(8)
                        .background(Color.black.opacity(0.28))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }

                // Leak Finder
                VStack(alignment: .leading, spacing: 6) {
                    Text("Phát hiện điểm yếu (Leak Finder)")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(CasinoTheme.gold)

                    ForEach(leaks) { leak in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(leak.severity.rawValue)
                                    .font(.system(size: 9.5, weight: .bold))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(leakColor(leak.severity).opacity(0.22))
                                    .foregroundStyle(leakColor(leak.severity))
                                    .clipShape(Capsule())
                                Text(leak.title)
                                    .font(.system(size: 11.5, weight: .bold))
                                    .foregroundStyle(.white)
                            }
                            Text(leak.detail)
                                .font(.system(size: 11))
                                .foregroundStyle(CasinoTheme.textSecondary)
                            Text("Cách sửa: \(leak.fixTip)")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(CasinoTheme.emerald)
                        }
                        .padding(9)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(CasinoTheme.surfaceElevated)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                }

                // Chốt Sổ Tiền Mặt (VND) table for all seats
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Chốt Sổ Tiền Mặt (1 Buy-in = $1,000 = 20k)")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(CasinoTheme.gold)
                        Spacer()
                    }

                    VStack(spacing: 4) {
                        HStack {
                            Text("Người chơi").frame(maxWidth: .infinity, alignment: .leading)
                            Text("Buy-in").frame(width: 48, alignment: .trailing)
                            Text("Stack").frame(width: 60, alignment: .trailing)
                            Text("Lời/Lỗ").frame(width: 68, alignment: .trailing)
                        }
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(CasinoTheme.textMuted)
                        .padding(.horizontal, 8)

                        ForEach(vm.gameState.players) { p in
                            let netVND = p.netProfitVND
                            let netColor: Color = netVND > 0 ? CasinoTheme.emerald : (netVND < 0 ? CasinoTheme.danger : CasinoTheme.textSecondary)
                            HStack {
                                HStack(spacing: 4) {
                                    Text(p.name)
                                        .font(.system(size: 11, weight: p.isHero ? .bold : .medium))
                                        .foregroundStyle(p.isHero ? CasinoTheme.gold : .white)
                                        .lineLimit(1)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)

                                Text("\(p.buyInCount)×20k")
                                    .font(.system(size: 10.5, design: .monospaced))
                                    .foregroundStyle(CasinoTheme.textSecondary)
                                    .frame(width: 48, alignment: .trailing)

                                Text(PokerCurrency.formatChips(p.chips))
                                    .font(.system(size: 10.5, design: .monospaced))
                                    .foregroundStyle(.white)
                                    .frame(width: 60, alignment: .trailing)

                                Text(PokerCurrency.formatVND(netVND, signed: true))
                                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                                    .foregroundStyle(netColor)
                                    .frame(width: 68, alignment: .trailing)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(p.isHero ? CasinoTheme.goldSoft : CasinoTheme.surfaceElevated.opacity(0.65))
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                        }
                    }
                }
            }
            .padding(12)
        }
    }

    private func kpiCard(title: String, value: String, sub: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 10))
                .foregroundStyle(CasinoTheme.textMuted)
            Text(value)
                .font(.system(size: 15, weight: .heavy, design: .monospaced))
                .foregroundStyle(color)
            Text(sub)
                .font(.system(size: 9.5, design: .monospaced))
                .foregroundStyle(CasinoTheme.textSecondary)
                .lineLimit(1)
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(CasinoTheme.surfaceElevated)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private func bankrollChartView(points: [BankrollPoint]) -> some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let values = points.map { Double($0.cumulativeNetVND) }
            let minVal = min(0.0, values.min() ?? 0.0)
            let maxVal = max(20_000.0, values.max() ?? 20_000.0)
            let span = max(1_000.0, maxVal - minVal)

            ZStack {
                // Zero baseline
                let zeroY = h - ((0 - minVal) / span) * h
                Path { p in
                    p.move(to: CGPoint(x: 0, y: zeroY))
                    p.addLine(to: CGPoint(x: w, y: zeroY))
                }
                .stroke(Color.white.opacity(0.18), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))

                if points.count >= 2 {
                    Path { path in
                        for (idx, pt) in points.enumerated() {
                            let x = CGFloat(idx) / CGFloat(max(1, points.count - 1)) * w
                            let y = h - CGFloat((Double(pt.cumulativeNetVND) - minVal) / span) * h
                            if idx == 0 {
                                path.move(to: CGPoint(x: x, y: y))
                            } else {
                                path.addLine(to: CGPoint(x: x, y: y))
                            }
                        }
                    }
                    .stroke(
                        (points.last?.cumulativeNetVND ?? 0) >= 0 ? CasinoTheme.emerald : CasinoTheme.danger,
                        style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round)
                    )
                }
            }
        }
    }

    private func leakColor(_ sev: LeakReport.Severity) -> Color {
        switch sev {
        case .high: CasinoTheme.danger
        case .medium: CasinoTheme.warning
        case .good: CasinoTheme.emerald
        }
    }
}
