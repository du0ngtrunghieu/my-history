import SwiftUI
import PokerCore

struct SeatView: View {
    let player: Player
    let isButton: Bool
    let isCurrentActor: Bool
    let isWinner: Bool
    let showArchetype: Bool
    let showHUD: Bool
    let fourColorDeck: Bool
    let revealBotCards: Bool

    var body: some View {
        let cardW: CGFloat = player.isHero ? 42 : 31
        let cardH: CGFloat = player.isHero ? 58 : 44
        let boxWidth: CGFloat = player.isHero ? 168 : 138

        VStack(spacing: 4) {
            // Hole cards floating above player badge
            if !player.isSittingOut && player.holeCards.count == 2 {
                let faceUp = player.isHero || player.revealedAtShowdown || (revealBotCards && isWinner)
                HStack(spacing: player.isHero ? 6 : 3) {
                    PlayingCardView(
                        card: player.holeCards[0],
                        faceDown: !faceUp,
                        fourColorDeck: fourColorDeck,
                        width: cardW,
                        height: cardH,
                        highlightGold: isWinner
                    )
                    PlayingCardView(
                        card: player.holeCards[1],
                        faceDown: !faceUp,
                        fourColorDeck: fourColorDeck,
                        width: cardW,
                        height: cardH,
                        highlightGold: isWinner
                    )
                }
                .opacity(player.isFolded ? 0.28 : 1.0)
                .offset(y: 4)
            }

            // Main seat plate
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    Text(player.position.shortName)
                        .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(positionBadgeColor.opacity(0.25))
                        .foregroundStyle(positionBadgeColor)
                        .clipShape(Capsule())

                    Text(player.name)
                        .font(.system(size: player.isHero ? 12 : 11, weight: .semibold))
                        .foregroundStyle(player.isHero ? CasinoTheme.gold : CasinoTheme.textPrimary)
                        .lineLimit(1)

                    Spacer(minLength: 2)

                    if isButton {
                        Text("D")
                            .font(.system(size: 9.5, weight: .black, design: .rounded))
                            .frame(width: 16, height: 16)
                            .background(CasinoTheme.gold)
                            .foregroundStyle(.black)
                            .clipShape(Circle())
                    }
                }

                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(PokerCurrency.formatChips(player.chips))
                        .font(.system(size: player.isHero ? 13 : 11.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white)

                    Text(PokerCurrency.formatVND(PokerCurrency.chipsToVND(player.chips)))
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(CasinoTheme.textSecondary)

                    Spacer(minLength: 2)
                }

                if !player.isHero && (showArchetype || showHUD) {
                    HStack(spacing: 4) {
                        if showArchetype, let arch = player.archetype {
                            Text(arch.shortTag)
                                .font(.system(size: 8.5, weight: .bold))
                                .padding(.horizontal, 4)
                                .padding(.vertical, 1)
                                .background(CasinoTheme.archetypeColor(arch).opacity(0.22))
                                .foregroundStyle(CasinoTheme.archetypeColor(arch))
                                .clipShape(RoundedRectangle(cornerRadius: 4))
                        }
                        if showHUD && player.hud.handsPlayed > 0 {
                            Text("V/P \(player.hud.compactLabel)")
                                .font(.system(size: 8.5, weight: .medium, design: .monospaced))
                                .foregroundStyle(CasinoTheme.textMuted)
                        }
                        Spacer(minLength: 0)
                    }
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .frame(width: boxWidth)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(
                        player.isHero
                            ? Color(red: 0.10, green: 0.15, blue: 0.19)
                            : CasinoTheme.surface.opacity(0.95)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(
                        borderStrokeColor,
                        lineWidth: isCurrentActor || isWinner ? 2.2 : 1.0
                    )
            )
            .shadow(
                color: isCurrentActor ? CasinoTheme.gold.opacity(0.55) : .black.opacity(0.45),
                radius: isCurrentActor ? 9 : 4
            )
            .opacity(player.isFolded ? 0.55 : 1.0)

            // Last action pill
            if let last = player.lastAction {
                Text(last.text)
                    .font(.system(size: 9.5, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(CasinoTheme.actionBadgeColor(last.kind))
                    .clipShape(Capsule())
                    .shadow(color: .black.opacity(0.3), radius: 2)
            }
        }
    }

    private var positionBadgeColor: Color {
        switch player.position {
        case .btn: CasinoTheme.gold
        case .sb, .bb: CasinoTheme.infoBlue
        case .co, .hj: CasinoTheme.emerald
        default: Color(white: 0.72)
        }
    }

    private var borderStrokeColor: Color {
        if isWinner { return CasinoTheme.emerald }
        if isCurrentActor { return CasinoTheme.gold }
        if player.isHero { return CasinoTheme.gold.opacity(0.45) }
        return Color.white.opacity(0.14)
    }
}
