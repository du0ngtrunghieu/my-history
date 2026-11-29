import SwiftUI
import PokerCore

struct RangeChartView: View {
    @ObservedObject var vm: TableViewModel

    var body: some View {
        let positions = Position.rfiPositions(for: vm.config.tableSize)
        let activePos = positions.contains(vm.selectedRangePosition) ? vm.selectedRangePosition : (positions.first ?? .utg)
        let cells = PreflopRanges.buildChartMatrix(position: activePos, tableSize: vm.config.tableSize)
        let heroCode: String? = {
            guard let cards = vm.gameState.hero?.holeCards, cards.count == 2 else { return nil }
            return CanonicalHand(cards: cards).code
        }()

        let playableCount = cells.filter { $0.action != .fold }.count
        let pct = Int((Double(playableCount) / 169.0 * 100.0).rounded())

        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text("Bảng Range Preflop — Bàn \(vm.config.tableSize.displayName)")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(CasinoTheme.gold)

                // Position pills
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        ForEach(positions, id: \.rawValue) { pos in
                            Button(pos.shortName) {
                                vm.selectedRangePosition = pos
                            }
                            .font(.system(size: 11, weight: .bold))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(activePos == pos ? CasinoTheme.gold : CasinoTheme.surfaceElevated)
                            .foregroundStyle(activePos == pos ? .black : CasinoTheme.textSecondary)
                            .clipShape(Capsule())
                            .buttonStyle(.plain)
                        }
                    }
                }

                HStack {
                    Text("\(activePos.vietnameseDescription)")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(CasinoTheme.textSecondary)
                    Spacer()
                    Text("Mở ~\(pct)%")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(CasinoTheme.emerald)
                }

                // 13x13 Matrix
                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 13),
                    spacing: 2
                ) {
                    ForEach(cells) { cell in
                        let isHeroHand = (cell.code == heroCode)
                        Text(cell.code)
                            .font(.system(size: 8.5, weight: isHeroHand ? .black : .semibold, design: .monospaced))
                            .frame(maxWidth: .infinity, minHeight: 23)
                            .background(cellColor(cell.action))
                            .foregroundStyle(cell.action == .fold ? Color.white.opacity(0.45) : Color.white)
                            .overlay(
                                RoundedRectangle(cornerRadius: 3)
                                    .strokeBorder(
                                        isHeroHand ? CasinoTheme.gold : Color.clear,
                                        lineWidth: isHeroHand ? 2 : 0
                                    )
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 3))
                    }
                }
                .padding(6)
                .background(Color.black.opacity(0.28))
                .clipShape(RoundedRectangle(cornerRadius: 10))

                // Legend
                HStack(spacing: 10) {
                    legendItem(color: Color(red: 0.78, green: 0.24, blue: 0.26), label: "Raise/Mở")
                    legendItem(color: Color(red: 0.76, green: 0.54, blue: 0.16), label: "Trộn")
                    legendItem(color: Color(red: 0.16, green: 0.54, blue: 0.38), label: "Call/Limp")
                    legendItem(color: Color(white: 0.16), label: "Fold")
                }
                .font(.system(size: 10))

                if let heroCode {
                    let heroCell = cells.first { $0.code == heroCode }
                    HStack(spacing: 6) {
                        Image(systemName: "hand.point.right.fill")
                            .foregroundStyle(CasinoTheme.gold)
                        Text("Bài hiện tại: \(heroCode) → \(heroCell?.action.rawValue ?? "Fold") ở \(activePos.shortName)")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(CasinoTheme.goldSoft)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }
            }
            .padding(12)
        }
    }

    private func cellColor(_ action: RangeActionKind) -> Color {
        switch action {
        case .raise: Color(red: 0.78, green: 0.24, blue: 0.26)
        case .mixed: Color(red: 0.76, green: 0.54, blue: 0.16)
        case .call: Color(red: 0.16, green: 0.54, blue: 0.38)
        case .fold: Color(white: 0.16)
        }
    }

    private func legendItem(color: Color, label: String) -> some View {
        HStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 2)
                .fill(color)
                .frame(width: 10, height: 10)
            Text(label)
                .foregroundStyle(CasinoTheme.textSecondary)
        }
    }
}
