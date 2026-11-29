import SwiftUI
import PokerCore

struct PokerTableView: View {
    @ObservedObject var vm: TableViewModel

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let state = vm.gameState
            let coords = seatCoordinates(for: state.players.count)
            let winnerSeats = Set(state.winners.map(\.seatIndex))

            ZStack {
                // Ambient casino backdrop
                RadialGradient(
                    colors: [Color(red: 0.07, green: 0.11, blue: 0.13), CasinoTheme.background],
                    center: .center,
                    startRadius: 80,
                    endRadius: max(w, h) * 0.75
                )

                // Outer wooden/leather rail + felt oval
                ZStack {
                    Capsule(style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [Color(red: 0.18, green: 0.12, blue: 0.08), CasinoTheme.railDark],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(CasinoTheme.gold.opacity(0.28), lineWidth: 2)
                        )
                        .shadow(color: .black.opacity(0.65), radius: 24, y: 10)

                    Capsule(style: .continuous)
                        .fill(
                            RadialGradient(
                                colors: [CasinoTheme.feltCenter, CasinoTheme.feltEdge],
                                center: .center,
                                startRadius: 30,
                                endRadius: max(w, h) * 0.42
                            )
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(CasinoTheme.gold.opacity(0.22), lineWidth: 1.5)
                                .padding(14)
                        )
                        .padding(16)
                }
                .frame(width: max(320, w * 0.80), height: max(240, h * 0.72))
                .position(x: w * 0.50, y: h * 0.49)

                // Center pot, community cards, and ticker
                centerTableOverlay(state: state)
                    .position(x: w * 0.50, y: h * 0.48)

                // Inner-table street bet chips for each player
                ForEach(Array(state.players.enumerated()), id: \.element.seatIndex) { idx, player in
                    if player.currentStreetBet > 0 && idx < coords.count {
                        let seatPt = coords[idx]
                        let betX = seatPt.x + (0.50 - seatPt.x) * 0.34
                        let betY = seatPt.y + (0.48 - seatPt.y) * 0.34
                        HStack(spacing: 4) {
                            Circle()
                                .fill(CasinoTheme.gold)
                                .frame(width: 9, height: 9)
                                .overlay(Circle().stroke(Color.black.opacity(0.4), lineWidth: 1))
                            Text(PokerCurrency.formatChips(player.currentStreetBet))
                                .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                .foregroundStyle(.white)
                        }
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Color.black.opacity(0.62))
                        .clipShape(Capsule())
                        .overlay(Capsule().strokeBorder(CasinoTheme.gold.opacity(0.45), lineWidth: 0.8))
                        .position(x: w * betX, y: h * betY)
                    }
                }

                // Player seats around the oval
                ForEach(Array(state.players.enumerated()), id: \.element.seatIndex) { idx, player in
                    if idx < coords.count {
                        let pt = coords[idx]
                        SeatView(
                            player: player,
                            isButton: state.buttonSeatIndex == player.seatIndex,
                            isCurrentActor: !state.isHandFinished && state.currentActorSeatIndex == player.seatIndex,
                            isWinner: state.isHandFinished && winnerSeats.contains(player.seatIndex),
                            showArchetype: vm.config.showBotArchetypes,
                            showHUD: vm.config.showBotHUD,
                            fourColorDeck: vm.config.fourColorDeck,
                            revealBotCards: vm.config.revealBotCardsAtEnd
                        )
                        .position(x: w * pt.x, y: h * pt.y)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func centerTableOverlay(state: GameState) -> some View {
        VStack(spacing: 10) {
            // Street & Pot header
            HStack(spacing: 10) {
                Text("Ván #\(state.handNumber) · \(state.street.shortName)")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(CasinoTheme.gold)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3)
                    .background(Color.black.opacity(0.45))
                    .clipShape(Capsule())

                HStack(spacing: 5) {
                    Image(systemName: "circle.grid.2x1.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(CasinoTheme.gold)
                    Text("POT: \(PokerCurrency.formatDual(state.totalPot))")
                        .font(.system(size: 13, weight: .heavy, design: .monospaced))
                        .foregroundStyle(.white)
                    Text("(\(PokerCurrency.formatBB(state.totalPot)))")
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(CasinoTheme.gold)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
                .background(Color.black.opacity(0.55))
                .clipShape(Capsule())
                .overlay(Capsule().strokeBorder(CasinoTheme.gold.opacity(0.4), lineWidth: 1))
            }

            // Side pots if multiple exist
            let pots = state.currentPots
            if pots.count > 1 {
                HStack(spacing: 6) {
                    ForEach(Array(pots.enumerated()), id: \.offset) { idx, slice in
                        Text("\(idx == 0 ? "Main" : "Side \(idx)"): \(PokerCurrency.formatChips(slice.amount))")
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundStyle(CasinoTheme.textSecondary)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Color.black.opacity(0.42))
                            .clipShape(Capsule())
                    }
                }
            }

            // 5 Community card slots
            HStack(spacing: 8) {
                ForEach(0..<5, id: \.self) { index in
                    if index < state.communityCards.count {
                        PlayingCardView(
                            card: state.communityCards[index],
                            faceDown: false,
                            fourColorDeck: vm.config.fourColorDeck,
                            width: 56,
                            height: 80
                        )
                        .transition(.scale.combined(with: .opacity))
                    } else {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.14), style: StrokeStyle(lineWidth: 1.2, dash: [4, 3]))
                            .background(Color.black.opacity(0.14).clipShape(RoundedRectangle(cornerRadius: 8)))
                            .frame(width: 56, height: 80)
                    }
                }
            }

            // Hero live made hand badge or winner banner
            if state.isHandFinished, !state.handSummaryInsight.isEmpty {
                Text(state.handSummaryInsight)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 4)
                    .background(CasinoTheme.gold)
                    .clipShape(Capsule())
                    .shadow(color: .black.opacity(0.4), radius: 4)
            } else if let madeText = vm.heroCurrentMadeHandText {
                Text("Bài của bạn: \(madeText)")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(CasinoTheme.emerald)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 3)
                    .background(Color.black.opacity(0.55))
                    .clipShape(Capsule())
            }

            // Recent 3 action lines
            let recentEvents = Array(state.actionLog.suffix(3))
            if !recentEvents.isEmpty {
                VStack(spacing: 1) {
                    ForEach(recentEvents) { evt in
                        Text("\(evt.position.shortName) \(evt.playerName): \(evt.displayText)")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(evt.isHero ? CasinoTheme.gold : Color.white.opacity(0.68))
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Color.black.opacity(0.32))
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
        }
    }

    private func seatCoordinates(for count: Int) -> [CGPoint] {
        switch count {
        case 8:
            return [
                CGPoint(x: 0.50, y: 0.87), // Hero
                CGPoint(x: 0.18, y: 0.78),
                CGPoint(x: 0.09, y: 0.48),
                CGPoint(x: 0.19, y: 0.18),
                CGPoint(x: 0.50, y: 0.11),
                CGPoint(x: 0.81, y: 0.18),
                CGPoint(x: 0.91, y: 0.48),
                CGPoint(x: 0.82, y: 0.78)
            ]
        case 9:
            return [
                CGPoint(x: 0.50, y: 0.87), // Hero
                CGPoint(x: 0.21, y: 0.81),
                CGPoint(x: 0.09, y: 0.53),
                CGPoint(x: 0.16, y: 0.22),
                CGPoint(x: 0.39, y: 0.11),
                CGPoint(x: 0.61, y: 0.11),
                CGPoint(x: 0.84, y: 0.22),
                CGPoint(x: 0.91, y: 0.53),
                CGPoint(x: 0.79, y: 0.81)
            ]
        default: // 10-max
            return [
                CGPoint(x: 0.50, y: 0.87), // Hero
                CGPoint(x: 0.22, y: 0.81),
                CGPoint(x: 0.09, y: 0.57),
                CGPoint(x: 0.13, y: 0.27),
                CGPoint(x: 0.32, y: 0.12),
                CGPoint(x: 0.50, y: 0.10),
                CGPoint(x: 0.68, y: 0.12),
                CGPoint(x: 0.87, y: 0.27),
                CGPoint(x: 0.91, y: 0.57),
                CGPoint(x: 0.78, y: 0.81)
            ]
        }
    }
}
