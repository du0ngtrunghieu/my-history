import SwiftUI
import PokerCore

struct MainWindowView: View {
    @ObservedObject var vm: TableViewModel

    var body: some View {
        VStack(spacing: 0) {
            topStatusBar

            HStack(spacing: 0) {
                VStack(spacing: 0) {
                    PokerTableView(vm: vm)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    ActionBarView(vm: vm)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if vm.isSidebarVisible {
                    AICoachSidebarView(vm: vm)
                        .frame(width: 395)
                }
            }
        }
        .background(CasinoTheme.background)
        .preferredColorScheme(.dark)
        .sheet(isPresented: $vm.showSettingsSheet) {
            SettingsSheetView(vm: vm)
        }
        .onKeyPress(phases: .down) { press in
            if vm.showSettingsSheet { return .ignored }
            if vm.handleKeyboardShortcut(press.key) {
                return .handled
            }
            return .ignored
        }
    }

    private var topStatusBar: some View {
        let heroChips = vm.gameState.hero?.chips ?? 0
        let netChips = vm.heroNetSessionChips
        let netColor: Color = netChips > 0 ? CasinoTheme.emerald : (netChips < 0 ? CasinoTheme.danger : CasinoTheme.textSecondary)

        return HStack(spacing: 12) {
            // Branding & Stakes Pill
            HStack(spacing: 8) {
                Image(systemName: "suit.spade.fill")
                    .foregroundStyle(CasinoTheme.gold)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Poker Trainer VN")
                        .font(.system(size: 13, weight: .heavy))
                        .foregroundStyle(.white)
                    Text("SB $5 / BB $10 · 1 Buy-in = $1,000 = 20k")
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(CasinoTheme.gold)
                }
            }

            Divider().frame(height: 24)

            // 8 / 9 / 10 player instant switcher
            HStack(spacing: 3) {
                ForEach(TableSize.allCases) { size in
                    Button(size.displayName) {
                        vm.switchTableSize(size)
                    }
                    .font(.system(size: 11, weight: .bold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(vm.config.tableSize == size ? CasinoTheme.gold : CasinoTheme.surfaceElevated)
                    .foregroundStyle(vm.config.tableSize == size ? .black : CasinoTheme.textSecondary)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .buttonStyle(.plain)
                }
            }

            // Drill Badge
            Button {
                vm.showSettingsSheet = true
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "target")
                        .font(.system(size: 10.5))
                    Text(vm.config.drillMode.rawValue)
                        .font(.system(size: 11, weight: .semibold))
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(CasinoTheme.surfaceElevated)
                .foregroundStyle(CasinoTheme.infoBlue)
                .clipShape(Capsule())
            }
            .buttonStyle(.plain)

            Spacer()

            // Hero Stack & Net VND
            HStack(spacing: 12) {
                VStack(alignment: .trailing, spacing: 1) {
                    Text("Stack hiện tại")
                        .font(.system(size: 9.5))
                        .foregroundStyle(CasinoTheme.textMuted)
                    Text(PokerCurrency.formatDual(heroChips))
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white)
                }

                VStack(alignment: .trailing, spacing: 1) {
                    Text("Lời/Lỗ phiên")
                        .font(.system(size: 9.5))
                        .foregroundStyle(CasinoTheme.textMuted)
                    Text(PokerCurrency.formatDual(netChips, signed: true))
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(netColor)
                }
            }

            Divider().frame(height: 24)

            // Coach Mode Quick Toggle
            Button {
                var updated = vm.config
                updated.coachMode = (updated.coachMode == .guidedLive) ? .examMode : .guidedLive
                vm.applyUpdatedConfig(updated)
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: vm.config.coachMode == .guidedLive ? "lightbulb.fill" : "graduationcap.fill")
                    Text(vm.config.coachMode == .guidedLive ? "AI Hướng dẫn" : "Thi đấu")
                        .font(.system(size: 11, weight: .bold))
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(CasinoTheme.goldSoft)
                .foregroundStyle(CasinoTheme.gold)
                .clipShape(Capsule())
            }
            .buttonStyle(.plain)

            // Rebuy button
            Button {
                vm.rebuyHero()
            } label: {
                Label("+20k", systemImage: "plus.circle.fill")
                    .font(.system(size: 11, weight: .bold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(CasinoTheme.surfaceElevated)
                    .foregroundStyle(CasinoTheme.emerald)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .help("Rebuy +1,000 chip (+20k VND)")

            // Sidebar Toggle
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    vm.isSidebarVisible.toggle()
                }
            } label: {
                Image(systemName: "sidebar.right")
                    .font(.system(size: 13))
                    .foregroundStyle(vm.isSidebarVisible ? CasinoTheme.gold : CasinoTheme.textSecondary)
                    .padding(6)
                    .background(CasinoTheme.surfaceElevated)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            }
            .buttonStyle(.plain)
            .help("Ẩn/Hiện bảng AI Coach")

            // Settings button
            Button {
                vm.showSettingsSheet = true
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(CasinoTheme.textSecondary)
                    .padding(6)
                    .background(CasinoTheme.surfaceElevated)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            }
            .buttonStyle(.plain)
            .help("Cài đặt")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(CasinoTheme.surface)
        .overlay(alignment: .bottom) {
            Divider().background(Color.white.opacity(0.10))
        }
    }
}
